#!/usr/bin/env python3
"""Compare the cost of growing a mutable binary String on two Blood Ruby builds."""

import argparse
import json
import os
from pathlib import Path
from statistics import median
import subprocess

from benchmark import cpu_name, sha256

WORKLOAD = Path(__file__).with_name("benchmark-append.rb")
SIZES = (1000, 2000, 4000)
ROUNDS = 32


def report(binaries, cpu, samples):
    results = {}
    for binary in binaries:
        version = subprocess.check_output([binary, "-v"], text=True).strip()
        groups = {}
        for n in SIZES:
            values = samples[binary, n * 5]
            if len(values) != ROUNDS or min(values) <= 0:
                raise ValueError(f"Incomplete timings for {version}")
            groups[n * 5] = {"seconds": values, "median_ms": round(median(values) * 1000, 4)}
        results[version] = {"sha256": sha256(binary), "bytes": groups}
    if len(results) != 2:
        raise ValueError("Supply two different Blood Ruby versions")
    return {"workload": WORKLOAD.name, "sha256": sha256(WORKLOAD), "cpu": cpu,
            "cpu_model": cpu_name(), "runs": ROUNDS, "order": "alternating pairs", "engines": results}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--cpu", type=int, default=max(os.sched_getaffinity(0)))
    args = parser.parse_args()
    os.sched_setaffinity(0, {args.cpu})
    binaries = (args.before.resolve(), args.after.resolve())
    samples = {}
    for n in SIZES:
        for turn in range(ROUNDS):
            for binary in (binaries[::-1] if turn % 2 else binaries):
                raw = subprocess.check_output([binary, WORKLOAD, str(n)], text=True, timeout=30)
                length, seconds = raw.split()
                if int(length) != n * 5:
                    raise ValueError("Wrong string length")
                samples.setdefault((binary, int(length)), []).append(float(seconds))
    print(json.dumps(report(binaries, args.cpu, samples), indent=2))


if __name__ == "__main__":
    main()
