#!/usr/bin/env python3
"""Check every standalone Redmine response before reporting any timings."""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
from statistics import median

from report import ROOT, digest, read, verify

ROUTES = {"/": 2, "/login": 3, "/projects": 4, "/issues": 5, "/issues/1": 3, "/projects/ecookbook": 2}
ENGINES = ("cruby", "blood-ruby")
PAIRS = 4
ROUNDS = 6
FILES = ["bin/blood-ruby", "tools/rails/Redmine.lock", "tools/rails/pages.rb", "tools/rails/container.sh"]
FILES += [f"bin/libblood_ruby_{lib}.so" for lib in ("prism", "bcrypt", "commonmarker", "nokogiri")]


def positive(n):
    return type(n) is int and n > 0


def validate(row, engine, slot, cpu):
    tag = f"{engine} pair {slot + 1}"
    name = "ruby" if engine == "cruby" else engine
    verify(row["slot"] == slot and row["cpu"] == cpu and row["rounds"] == ROUNDS, f"Wrong run in {tag}")
    verify(row["engine"] == name and row["version"].startswith(name + " "), f"Wrong interpreter in {tag}")
    verify(row["redmine"] == "6.1.7.stable" and row["rails"] == "7.2.4" and row["sqlite"], f"Wrong bundle in {tag}")
    verify(row["queries"] == [11] and row["fields"] == [3], f"Changed anonymous visibility in {tag}")
    verify(positive(row["peak_rss_kib"]), f"Missing peak RSS in {tag}")
    verify(row["signatures"].keys() == ROUTES.keys(), f"Missing Redmine route in {tag}")
    for path, tokens in ROUTES.items():
        status, mime, title, size, count, sha = row["signatures"][path]
        verify(status == 200 and mime == "text/html; charset=utf-8" and title and positive(size)
               and count == tokens and re.fullmatch(r"[0-9a-f]{64}", sha), f"Bad response at {path} in {tag}")
    for metric in ("ns", "cpu_ns"):
        first = row["first_" + metric]
        samples = row[metric]
        verify(positive(row["boot_" + metric]) and first.keys() == samples.keys() == ROUTES.keys(),
               f"Missing {metric} in {tag}")
        for path, values in samples.items():
            verify(positive(first[path]) and len(values) == ROUNDS and all(map(positive, values)),
                   f"Incomplete {metric} at {path} in {tag}")


def summarize(runs):
    summary = {"version": runs[0]["version"], "sqlite": runs[0]["sqlite"],
               "peak_rss_kib": median(row["peak_rss_kib"] for row in runs)}
    for metric in ("ns", "cpu_ns"):
        cycles = [list(map(sum, zip(*row[metric].values()))) for row in runs]
        summary[metric] = {
            "boot": median(row["boot_" + metric] for row in runs),
            "first": median(sum(row["first_" + metric].values()) for row in runs),
            "warm": median(median(cycle) for cycle in cycles),
            "routes": {p: median(median(row[metric][p]) for row in runs) for p in ROUTES},
        }
    return summary


def collect(out, cpu, image):
    builds = {name: digest(ROOT / name) for name in FILES}
    checksums = (out / "pages-build.sha256").read_text().splitlines()
    verify(sorted(s.split()[0] for s in checksums) == sorted(builds.values()), "Changed build or benchmark source")
    model = re.search(r"^model name\s*:\s*(.+)$", Path("/proc/cpuinfo").read_text(), re.M)
    order = [list(ENGINES[::1 if i % 2 == 0 else -1]) for i in range(PAIRS)]
    samples = {engine: [] for engine in ENGINES}
    reference = None
    for slot, pair in enumerate(order):
        for engine in pair:
            row = read(out / f"pages-{engine}-{slot}.json")
            validate(row, engine, slot, cpu)
            if reference is None:
                reference = row["signatures"]
            for path, signature in reference.items():
                verify(row["signatures"][path] == signature, f"Different HTML at {path} in {engine} pair {slot + 1}")
            if samples[engine]:
                for key in ("version", "sqlite"):
                    verify(row[key] == samples[engine][0][key], f"Changed {key} in {engine} pair {slot + 1}")
            samples[engine].append(row)
    return {
        "utc": datetime.now(timezone.utc).isoformat(), "cpu": cpu, "cpu_model": model[1] if model else None,
        "image": image, "sha256": builds, "order": order, "rounds": ROUNDS,
        "summary": {engine: summarize(rows) for engine, rows in samples.items()}, "runs": samples,
    }


def display(data):
    rows = [data["summary"][engine] for engine in ENGINES]
    print(f"All six pages matched across {PAIRS} pairs of processes, {ROUNDS} warm rounds per process.")
    print("Median wall / CPU milliseconds      CRuby               blood-ruby")
    for label in ("boot", "first", "warm", *ROUTES):
        values = []
        for row in rows:
            ms = []
            for key in ("ns", "cpu_ns"):
                result = row[key]["routes"] if label in ROUTES else row[key]
                ms.append(result[label] / 1_000_000)
            values.append(f"{ms[0]:8.2f} / {ms[1]:7.2f}")
        print(f"{label:<24}  " + "    ".join(values))
    print("Median peak RSS (MiB)     " + "    ".join(f"{r['peak_rss_kib'] / 1024:18.1f}" for r in rows))
    print("SQLite version            " + "    ".join(f"{r['sqlite']:>18}" for r in rows))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("directory", type=Path)
    cli.add_argument("--cpu", type=int, required=True)
    cli.add_argument("--image", required=True)
    args = cli.parse_args()
    report = collect(args.directory, args.cpu, args.image)
    dest = args.directory / "pages.json"
    dest.write_text(json.dumps(report, indent=2) + "\n")
    display(report)
    print(f"Raw samples and response signatures saved to {dest}")
