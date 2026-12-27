#!/usr/bin/env python3
"""Measure complete, checked Ruby program executions on Linux."""

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import resource
from statistics import median
import subprocess
import tempfile
from time import perf_counter_ns

from runtimes import ROOT, RUNTIMES, binary, environment, version


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def cpu_name():
    for line in Path("/proc/cpuinfo").read_text().splitlines():
        if line.startswith("model name"):
            return line.split(":", 1)[1].strip()
    return platform.machine()


def child_cpu():
    # Children run serially. This excludes time another process held the CPU.
    stat = resource.getrusage(resource.RUSAGE_CHILDREN)
    return stat.ru_utime + stat.ru_stime


def execute(command, env, expected, timeout):
    cpu = child_cpu()
    before = perf_counter_ns()
    result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True,
                            stdin=subprocess.DEVNULL, timeout=timeout)
    elapsed = perf_counter_ns() - before
    if result.returncode or result.stdout != expected:
        raise SystemExit(f"Failed {command}: exit {result.returncode}, "
                         f"stdout {result.stdout[:160]!r}, expected {expected!r}, "
                         f"stderr {result.stderr[:500]!r}")
    return round(elapsed / 1e6, 4), round((child_cpu() - cpu) * 1000, 4)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=15)
    parser.add_argument("--repeat", type=int, default=1, help="copies of the work per process")
    parser.add_argument("--warmup", type=int, default=2)
    parser.add_argument("--rss-runs", type=int, default=3)
    parser.add_argument("--timeout", type=float, default=30)
    parser.add_argument("--seed", type=int, default=1729)
    parser.add_argument("--cpu", type=int, help="default: last allowed CPU")
    parser.add_argument("--runtime", action="append", choices=RUNTIMES)
    parser.add_argument("--previous", type=Path, help="pair Blood Ruby with this previously released executable")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--live-output", type=Path, help="atomically refresh a JSON snapshot after each checked timing")
    args = parser.parse_args()
    if args.verify_only and args.live_output:
        parser.error("--verify-only does not collect timing samples for a live run")
    if args.runtime and len(set(args.runtime)) != len(args.runtime):
        parser.error("select each runtime only once")
    if min(args.warmup, args.rss_runs) < 0 or min(args.runs, args.repeat) < 1 or args.timeout <= 0:
        parser.error("invalid run count or timeout")
    if hasattr(os, "sched_getaffinity"):
        allowed = sorted(os.sched_getaffinity(0))
        cpu = args.cpu if args.cpu is not None else allowed[-1]
        if cpu not in allowed:
            parser.error(f"choose one of {allowed}")
        os.sched_setaffinity(0, {cpu})
    else:
        parser.error("use a Linux machine with CPU affinity support")
    env = environment()
    names = args.runtime or list(RUNTIMES)
    executables = {name: binary(name) for name in names}
    if args.previous:
        if "blood-ruby" not in executables:
            parser.error("--previous requires blood-ruby")
        args.previous = args.previous.resolve()
        if not args.previous.is_file() or not os.access(args.previous, os.X_OK):
            parser.error("--previous requires an executable")
        if sha256(args.previous) == sha256(executables["blood-ruby"]):
            parser.error("--previous and the current binary are identical")
        if not version(args.previous).startswith("blood-ruby "):
            parser.error("--previous requires a Blood Ruby executable")
    print(f"{cpu_name()} on CPU {cpu}", flush=True)
    versions = {k: version(v) for k, v in executables.items()}
    for name, text in versions.items():
        print(f"{name:8} {text}", flush=True)

    expected = json.loads((ROOT / "bench/expected.json").read_text())
    if set(expected) != {p.stem for p in (ROOT / "bench").glob("*.rb")}:
        parser.error("bench/expected.json must have one entry per program")
    programs = {key: f"bench/{key}.rb" for key in expected}
    with tempfile.TemporaryDirectory(prefix="blood-ruby-run-") as temp:
        if args.repeat > 1:
            for key, file in programs.items():
                path = Path(temp) / f"{key}.rb"
                code = (ROOT / file).read_bytes()
                path.write_bytes(f"{args.repeat}.times do\n".encode() + code + b"\nend\n")
                programs[key] = str(path)
                expected[key] *= args.repeat
        measure(args, cpu, env, names, executables, versions, programs, expected)


def measure(args, cpu, env, names, executables, versions, programs, expected):
    commands = {(key, name): [exe, file] for key, file in programs.items()
                for name, exe in executables.items()}
    order = list(commands)
    if args.previous:
        for key, file in programs.items():
            commands[key, "previous"] = [str(args.previous), file]
    for (key, _), command in commands.items():
        execute(command, env, expected[key].encode(), args.timeout)
    print(f"{len(commands)} outputs verified", flush=True)
    if args.verify_only:
        return
    data = {
        "utc": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        "os": platform.system() + " " + platform.release(),
        "architecture": platform.machine(), "cpu_model": cpu_name(), "cpu": cpu,
        "seed": args.seed, "repeat": args.repeat, "runs": args.runs, "warmup": args.warmup, "rss_runs": args.rss_runs,
        "versions": versions, "executables_sha256": {k: sha256(v) for k, v in executables.items()},
        "programs_sha256": {k: sha256(ROOT / v) for k, v in programs.items()},
        "samples": {key: {name: {"wall_ms": [], "cpu_ms": [], "peak_kib": []} for name in names}
                    for key in expected},
    }
    samples = data["samples"]
    if args.previous:
        data["previous"] = {
            "version": version(args.previous), "sha256": sha256(args.previous),
            "order": "alternating pairs, current first in measured round 1",
            "samples": {key: {"wall_ms": [], "cpu_ms": [], "peak_kib": []} for key in expected},
        }

    def ordered_round(index):
        # The previous binary never enters the four-engine leaderboard.
        # Place the pair together, flipping their order every round.
        rng.shuffle(order)
        for key, name in order:
            paired = args.previous and name == "blood-ruby"
            if paired and index % 2:
                yield key, "previous", data["previous"]["samples"][key]
            yield key, name, samples[key][name]
            if paired and not index % 2:
                yield key, "previous", data["previous"]["samples"][key]

    def snapshot():
        # Keep disk writes and JSON encoding outside the measured subprocess.
        # Readers see either the complete previous sample or the complete next one.
        target = args.live_output
        target.parent.mkdir(exist_ok=True, parents=True)
        out = tempfile.NamedTemporaryFile(mode="w", dir=target.parent, delete=False)
        try:
            with out:
                json.dump(data, out, separators=(",", ":"))
            os.replace(out.name, target)
        finally:
            Path(out.name).unlink(missing_ok=True)

    if args.live_output:
        snapshot()
    rng = random.Random(args.seed)
    for index in range(-args.warmup, args.runs):
        for key, name, output in ordered_round(index):
            ms, cpu_ms = execute(commands[key, name], env, expected[key].encode(), args.timeout)
            if index >= 0:
                output["wall_ms"].append(ms)
                output["cpu_ms"].append(cpu_ms)
                if args.live_output:
                    snapshot()
    # Keep the extra process used to collect RSS out of the wall-time samples.
    with tempfile.TemporaryDirectory(prefix="blood-ruby-rss-") as temp:
        path = Path(temp) / "rss"
        for index in range(args.rss_runs):
            for key, name, output in ordered_round(index):
                command = ["/usr/bin/time", "-f", "%M", "-o", path, *commands[key, name]]
                execute(command, env, expected[key].encode(), args.timeout)
                output["peak_kib"].append(int(path.read_text()))
                if args.live_output:
                    snapshot()
    for field, unit in [("wall_ms", "ms"), ("peak_kib", "KiB")]:
        if field == "peak_kib" and not args.rss_runs:
            continue
        print(f"\nMedian {unit:5}" + "".join(f"{n:>11}" for n in names))
        for key, row in samples.items():
            print(f"{key:12}" + "".join(f"{median(row[n][field]):11.3f}" for n in names))
    if args.output:
        args.output.parent.mkdir(exist_ok=True, parents=True)
        args.output.write_text(json.dumps(data, indent=2) + "\n")


if __name__ == "__main__":
    main()
