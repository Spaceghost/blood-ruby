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


def run_order(previous):
    if not previous:
        return [list(ENGINES[::1 if i % 2 == 0 else -1]) for i in range(PAIRS)]
    engines = ["cruby", "previous", "blood-ruby"]
    order = []
    for i in range(len(engines)):
        row = engines[i:] + engines[:i]
        order.extend((row, row[::-1]))
    return order


def positive(n):
    return type(n) is int and n > 0


def validate(row, engine, slot, cpu):
    tag = f"{engine} group {slot + 1}"
    name = "ruby" if engine == "cruby" else "blood-ruby"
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


def collect(out, cpu, image, source, snapshot, previous=None):
    builds = {name: digest(ROOT / name) for name in FILES}
    builds["redmine"] = digest(source)
    builds["fixtures"] = digest(snapshot)
    if previous:
        builds["previous"] = digest(previous)
    checksums = (out / "pages-build.sha256").read_text().splitlines()
    verify(sorted(s.split()[0] for s in checksums) == sorted(builds.values()), "Changed build or benchmark source")
    model = re.search(r"^model name\s*:\s*(.+)$", Path("/proc/cpuinfo").read_text(), re.M)
    order = run_order(previous)
    samples = {engine: [] for engine in order[0]}
    for slot, pair in enumerate(order):
        for engine in pair:
            samples[engine].append(read(out / f"pages-{engine}-{slot}.json"))
    data = {
        "utc": datetime.now(timezone.utc).isoformat(), "cpu": cpu, "cpu_model": model[1] if model else None,
        "image": image, "sha256": builds, "order": order, "rounds": ROUNDS,
        "summary": {engine: summarize(rows) for engine, rows in samples.items()}, "runs": samples,
    }
    verify_pages(data)
    return data


def verify_pages(data):
    builds = data["sha256"]
    previous = "previous" in builds
    order = run_order(previous)
    verify(data["order"] == order and data["rounds"] == ROUNDS, "Unbalanced Redmine run")
    verify(data["summary"].keys() == data["runs"].keys() == set(order[0]), "Missing runtime")
    verify(all(len(runs) == len(order) for runs in data["runs"].values()), "Wrong process count")
    keys = ["redmine", "fixtures", "bin/blood-ruby"] + (["previous"] if previous else [])
    for key in keys:
        verify(re.fullmatch(r"[0-9a-f]{64}", builds.get(key, "")), f"Missing {key} digest")
    if previous:
        before, after = [data["summary"][key] for key in ("previous", "blood-ruby")]
        verify(builds["previous"] != builds["bin/blood-ruby"] and before["version"] != after["version"],
               "Expected different Blood Ruby builds")
        verify(before["sqlite"] == after["sqlite"], "Blood Ruby SQLite versions differ")
    reference = data["runs"]["cruby"][0]["signatures"]
    for engine, runs in data["runs"].items():
        for slot, run in enumerate(runs):
            validate(run, engine, slot, data["cpu"])
            for path, signature in reference.items():
                verify(run["signatures"][path] == signature, f"Different HTML at {path} in {engine} group {slot + 1}")
            for key in ("version", "sqlite"):
                verify(run[key] == runs[0][key], f"Changed {key} in {engine} group {slot + 1}")
        verify(summarize(runs) == data["summary"][engine], f"Incorrect {engine} page medians")


def markdown(data):
    verify_pages(data)
    ref, blood = [data["summary"][engine] for engine in ENGINES]
    code = blood["version"].split()[1]
    labels = {"boot": "Load Rails environment", "first": "First six requests", "warm": "Six warm requests",
              "/": "Home", "/login": "Login form", "/projects": "Projects", "/issues": "Issue list",
              "/issues/1": "Issue 1", "/projects/ecookbook": "eCookbook overview"}
    lines = []
    for key, title in labels.items():
        values = []
        for metric in ("ns", "cpu_ns"):
            for runtime in (ref, blood):
                times = runtime[metric]
                elapsed = times["routes"][key] if key in ROUTES else times[key]
                values.append(f"{elapsed / 1e6:.2f}")
        lines.append("| " + " | ".join([title, *values]) + " |")
    table = "\n".join(lines)
    wall = blood["ns"]["warm"] / ref["ns"]["warm"]
    cpu = blood["cpu_ns"]["warm"] / ref["cpu_ns"]["warm"]
    rss = blood["peak_rss_kib"] / ref["peak_rss_kib"]
    groups = len(data["order"])
    matched = len(ROUTES) * len(data["runs"]) * groups * (1 + ROUNDS)
    selection = f"The runtimes alternated which went first in {groups} pairs of fresh processes."
    comparison = ""
    if "previous" in data["summary"]:
        selection = "All six orders of the three runtimes ran once. Each runtime started first twice."
        comparison = release_table(data, labels)
    return f"""# Standalone Redmine pages

Blood Ruby {code} and CRuby {ref["version"].split()[1]} served the same six routes in
Redmine 6.1.7 with Rails 7.2.4. After warmup, Blood Ruby took **{wall:.2f}× the wall
time** and **{cpu:.2f}× the CPU time** of CRuby. All runs left the
ActiveSupport accelerator off.

[Raw samples and hashes](pages.json) · [Reproduce](../tools/rails/README.md#standalone-redmine-pages) · [Redmine tests](redmine-vm.json) · [Separate CRuby adapter runs](redmine.md)

| Stage or route | CRuby wall ms | Blood Ruby wall ms | CRuby CPU ms | Blood Ruby CPU ms |
| --- | ---: | ---: | ---: | ---: |
{table}

Median peak RSS over the process lifetime was **{ref["peak_rss_kib"] / 1024:.1f} MiB**
on CRuby and **{blood["peak_rss_kib"] / 1024:.1f} MiB** on Blood Ruby ({rss:.2f}×).
All processes used the same locked gems and a private copy of the same fixture database. The CRuby sqlite3 gem used
SQLite {ref["sqlite"]}. Blood Ruby used SQLite {blood["sqlite"]} from the container.
Its native gem support for Prism, bcrypt, Commonmarker and Nokogiri was enabled.

Measured on {data["utc"][:10]} UTC with logical CPU {data["cpu"]} of {data["cpu_model"]}.
{selection}
Each process rendered all six routes once, then {ROUNDS} more times in rotating order.
Warm figures are the median across processes of each process's median. The
six-page total uses each round's sum, so per-route figures need not sum to it.

All {matched} responses matched the reference for their route. The check covered
every byte of HTML after normalizing {sum(ROUTES.values())} random form-name
suffixes per round. It also checked the queries and fields visible to an
anonymous visitor. These measurements cover the fixture pages only.
{comparison}"""


def release_table(data, labels):
    before, after = (data["summary"][k] for k in ("previous", "blood-ruby"))
    left, right = (v["version"].split()[1] for v in (before, after))
    lines = ["", f"## Blood Ruby {left} to {right}", "",
             "Both versions used the same four native gem libraries, with the ActiveSupport accelerator off.",
             "A negative change means less time. The last column counts groups where the newer build used less CPU.",
             "", f"| Stage or route | {left} wall ms | {right} wall ms | Wall change | {left} CPU ms | {right} CPU ms | CPU change | Less CPU |",
             "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for key, title in labels.items():
        def elapsed(row, metric):
            return row[metric]["routes"][key] if key in ROUTES else row[metric][key]

        values = [title]
        for metric in ("ns", "cpu_ns"):
            a, b = elapsed(before, metric), elapsed(after, metric)
            values.extend((f"{a/1e6:.2f}", f"{b/1e6:.2f}", f"{(b/a-1)*100:+.1f}%"))
        pairs = zip(data["runs"]["previous"], data["runs"]["blood-ruby"])
        lower = sum(elapsed(summarize([b]), "cpu_ns") < elapsed(summarize([a]), "cpu_ns") for a, b in pairs)
        values.append(f"{lower} of {len(data['order'])}")
        lines.append("| " + " | ".join(values) + " |")
    old, new = (f"{row['peak_rss_kib'] / 1024:.1f}" for row in (before, after))
    lines.extend(("", f"Median peak RSS rounded to **{new} MiB** for both releases." if old == new else
                  f"Median peak RSS changed from **{old} MiB** to **{new} MiB**."))
    return "\n".join(lines) + "\n"


def display(data):
    rows = list(data["summary"].values())
    print(f"All six pages matched across {len(data['order'])} groups, {ROUNDS} warm rounds per process.")
    print("Median wall / CPU ms      " + "    ".join(f"{k:>18}" for k in data["summary"]))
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
    cli.add_argument("--snapshot", type=Path, required=True)
    cli.add_argument("--source", type=Path, required=True)
    cli.add_argument("--previous", type=Path)
    cli.add_argument("--publish", action="store_true", help="Also refresh results/pages.json and pages.md")
    args = cli.parse_args()
    report = collect(args.directory, args.cpu, args.image, args.source, args.snapshot, args.previous)
    dest = args.directory / "pages.json"
    dest.write_text(json.dumps(report, indent=2) + "\n")
    if args.publish:
        (ROOT / "results/pages.json").write_bytes(dest.read_bytes())
        (ROOT / "results/pages.md").write_text(markdown(report))
    display(report)
    print(f"Raw samples and response signatures saved to {dest}")
