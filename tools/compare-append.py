#!/usr/bin/env python3
"""Compare the cost of growing a mutable binary String on two Blood Ruby builds."""

import argparse
import json
from math import isfinite
import os
from pathlib import Path
from statistics import median
import subprocess

from benchmark import child_cpu, cpu_name, sha256

WORKLOAD = Path(__file__).with_name("benchmark-append.rb")
SIZES = (1000, 2000, 4000)
ROUNDS = 32
BUFFERS = 32


def pairs(binaries):
    for n in SIZES:
        for turn in range(ROUNDS):
            for binary in (binaries[::-1] if turn % 2 else binaries):
                yield n, binary


def add_batch(results, binaries):
    """Keep the short elapsed samples and cross-check them with child CPU time."""
    # 0.12 lacks CLOCK_PROCESS_CPUTIME_ID. Time the whole child on both versions.
    # Each iteration still measures and verifies a fresh buffer in Ruby.
    if results["sha256"] != sha256(WORKLOAD) or os.sched_getaffinity(0) != {results["cpu"]}:
        raise ValueError("Append workload or CPU changed")
    script = f"# frozen_string_literal: true\n{BUFFERS}.times do\n{WORKLOAD.read_text()}\nend\n"
    rows = dict(zip(binaries, results["engines"].values(), strict=True))
    for binary, row in rows.items():
        if sha256(binary) != row["sha256"]:
            raise ValueError("Append interpreter changed")
        for size in row["bytes"].values():
            size["batch"] = {"process_cpu_seconds": [], "buffer_seconds": []}
    for n, binary in pairs(binaries):
        start = child_cpu()
        raw = subprocess.check_output([binary, "-e", script, str(n)], text=True, timeout=30)
        cpu = child_cpu() - start
        group = []
        for line in raw.splitlines():
            length, seconds = line.split()
            elapsed = float(seconds)
            if int(length) != n * 5 or not isfinite(elapsed) or elapsed <= 0:
                raise ValueError("Invalid batch result")
            group.append(elapsed)
        if len(group) != BUFFERS or cpu <= 0:
            raise ValueError("Incomplete append batch")
        batch = rows[binary]["bytes"][n * 5]["batch"]
        batch["process_cpu_seconds"].append(cpu)
        batch["buffer_seconds"].append(group)
    results["buffers_per_process"] = BUFFERS
    for row in rows.values():
        for size in row["bytes"].values():
            batch = size["batch"]
            batch["cpu_ms_per_buffer"] = round(median(batch["process_cpu_seconds"]) * 1000 / BUFFERS, 4)
            batch["wall_ms_per_buffer"] = round(median(map(median, batch["buffer_seconds"])) * 1000, 4)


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
    for n, binary in pairs(binaries):
        raw = subprocess.check_output([binary, WORKLOAD, str(n)], text=True, timeout=30)
        length, seconds = raw.split()
        if int(length) != n * 5:
            raise ValueError("Wrong string length")
        samples.setdefault((binary, int(length)), []).append(float(seconds))
    results = report(binaries, args.cpu, samples)
    add_batch(results, binaries)
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
