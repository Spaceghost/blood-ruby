#!/usr/bin/env python3
"""Render the checked four-way comparison from raw samples, without rerunning it."""

import json
from statistics import median

from runtimes import ROOT, RUNTIMES


LABELS = ("blood-ruby", "CRuby", "mruby", "ZRuby")
RESULTS = ROOT / "results"


def change(current, previous):
    percent = 100 * (current / previous - 1)
    return "0.0%" if abs(percent) < 0.05 else f"{percent:+.1f}%"


def table(first, rows, extra=()):
    columns = (first, *LABELS, *extra)
    lines = ["| " + " | ".join(columns) + " |", "|---|" + "---:|" * (len(columns) - 1)]
    lines.extend("| " + " | ".join(map(str, row)) + " |" for row in rows)
    return "\n".join(lines)


def times(data):
    rows = []
    for key, values in data["samples"].items():
        ms = [median(values[name]["wall_ms"]) / data["repeat"] for name in RUNTIMES]
        rows.append([f"[{key}](../bench/{key}.rb)", *[f"{n:.3f}" for n in ms],
                     f"{ms[0] / ms[1]:.2f}×"])
    return table("Workload", rows, ("blood-ruby / CRuby",))


def memory(data):
    rows = []
    for key, values in data["samples"].items():
        mib = [median(values[name]["peak_kib"]) / 1024 for name in RUNTIMES]
        rows.append([key, *[f"{n:.2f}" for n in mib]])
    return table("Workload", rows)


def compatibility(data):
    rows = []
    total = 0
    for suite, entry in data["suites"].items():
        total += entry["cases"]
        rows.append([f"{suite} ({entry['cases']})",
                     *[entry["passed"].get(k, 0) for k in RUNTIMES]])
    passed = [data["totals"][k]["pass"] for k in RUNTIMES]
    rows.append([f"**Total ({total})**", *[f"**{p}**" for p in passed]])
    rows.append(["Pass rate", *[f"{p / total:.1%}" for p in passed]])
    return table("Suite (cases)", rows)


def previous_report(cold, batch):
    if "previous" not in cold and "previous" not in batch:
        return ""
    old = cold["previous"]
    for data in (cold, batch):
        before = data["previous"]
        if before["version"] != old["version"] or before["sha256"] != old["sha256"]:
            raise ValueError("Previous runtime differs between runs")
        if before["sha256"] == data["executables_sha256"]["blood-ruby"]:
            raise ValueError("Identical interpreter for both versions")
        if before["samples"].keys() != data["samples"].keys() or data["samples"].keys() != cold["samples"].keys():
            raise ValueError("Different programs in comparison")
        for name, row in data["samples"].items():
            for samples in [*row.values(), before["samples"][name]]:
                for field, n in [("wall_ms", data["runs"]), ("cpu_ms", data["runs"]), ("peak_kib", data["rss_runs"])]:
                    if len(samples[field]) != n or any(t <= 0 for t in samples[field]):
                        raise ValueError(f"Incomplete samples for {name} {field}")

    previous = old["version"].split()[1]
    current = cold["versions"]["blood-ruby"].split()[1]
    text = [
        f"## Blood Ruby {previous} to {current}",
        "",
        "Both binaries ran the same scripts back to back, reversing order each round.",
        "Negative percentages mean less elapsed time or memory. Each change uses the",
        "ratio of the two medians. Small changes can come from noise on the shared host.",
        "",
        f"| Program | Single ms {previous} → {current} | Change | Repeated ms {previous} → {current} | Change | Peak MiB {previous} → {current} | Change |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for name in cold["samples"]:
        cells = [name]
        for data, field, unit in [(cold, "wall_ms", 1), (batch, "wall_ms", batch["repeat"]), (cold, "peak_kib", 1024)]:
            a = median(data["previous"]["samples"][name][field]) / unit
            b = median(data["samples"][name]["blood-ruby"][field]) / unit
            cells += [f"{a:.3f} → {b:.3f}", change(b, a)]
        text.append("| " + " | ".join(cells) + " |")
    text += ["", f"Previous binary SHA-256 `{old['sha256']}`.", "",
             "The raw files include child CPU milliseconds (user plus system time).",
             "Comparing those with wall time helps spot scheduling delays.", ""]
    return "\n".join(text) + "\n"


def processor_times(cold, batch):
    if "previous" not in cold:
        return ""
    lines = [
        "## CPU time",
        "",
        "Median user plus system milliseconds per program, excluding time",
        "waiting to be scheduled. Repeated runs divide by the repetition count.",
        "The last two columns compare Blood Ruby to its previous release.",
        "Positive changes mean more CPU time.",
        "",
    ]
    for title, data in [("Single invocation", cold), ("Repeated work", batch)]:
        rows = []
        for name, values in data["samples"].items():
            ms = [median(values[engine]["cpu_ms"]) / data["repeat"] for engine in RUNTIMES]
            old = median(data["previous"]["samples"][name]["cpu_ms"]) / data["repeat"]
            rows.append([name, *[f"{v:.3f}" for v in ms], f"{old:.3f}", change(ms[0], old)])
        lines += [table(title, rows, ("Previous VM", "CPU change")), ""]
    return "\n".join(lines) + "\n"


def main():
    cold, batch, checks = [json.loads((RESULTS / f"{name}.json").read_bytes())
                           for name in ("single", "batch", "bootstrap")]
    if cold["versions"] != batch["versions"] or checks["versions"] != cold["versions"]:
        raise SystemExit("Runtime versions differ across result files")
    if not cold["executables_sha256"] == batch["executables_sha256"] == checks["executables_sha256"]:
        raise SystemExit("Runtime binaries differ across benchmarks")
    if cold["repeat"] != 1 or batch["repeat"] <= 1:
        raise SystemExit("Expected one single run and one batched run")
    for field in ("cpu_model", "cpu", "os", "architecture"):
        if cold[field] != batch[field]:
            raise SystemExit(f"Different {field} in benchmark results")
    versions = "\n".join(f"- **{label}** · `{cold['versions'][name]}`"
                         for name, label in zip(RUNTIMES, LABELS))
    report = f"""# Local Ruby comparison

Measured on {cold['utc'][:10]} UTC with {cold['cpu_model']}, {cold['architecture']},
{cold['os']}. Each timing child inherited affinity to logical CPU {cold['cpu']}.
See the [build and reproduction instructions](../README.md#compare-the-runtimes).
For real application workloads, see [Redmine](redmine.md) and
[ActiveSupport methods across three Ruby engines](components.md).

{versions}

## Compatibility

The [RubySpec comparison](rubyspec.md) runs language, core, library and
command-line specs through upstream MSpec. It includes incomplete files,
example errors and matching passes on both engines.

The table below covers the smaller CRuby bootstrap selection on four engines.

{compatibility(checks)}

Each cell counts exact stdout and exit-status matches. [Individual failures](bootstrap.json)
are keyed by the source line of the corresponding assertion. The
[extractor](../tools/bootstrap_cases.rb) selects direct top-level `assert_equal` calls
with literal string values for both the expectation and the Ruby source from ten
[CRuby bootstrap files](https://github.com/ruby/ruby/tree/v4_1_0/bootstraptest).
The runner checks CRuby against the expected bytes and uses its exit status as
the reference, including programs that raise after registering an `at_exit` hook.
Each case runs in a fresh directory with a {checks['timeout_seconds']:g}-second timeout.

This sample emphasizes method calls, control flow, and literal syntax.
It excludes dynamically generated assertions, other assertion types, most
standard library APIs, and the rest of the Ruby test suite. These cases guided
development of blood-ruby. The percentages describe only this selection.

{previous_report(cold, batch)}## Single invocation

Median wall time in milliseconds per process over {cold['runs']} samples, with
{cold['warmup']} warm-up round{'' if cold['warmup'] == 1 else 's'}. Lower is faster. The ratio divides blood-ruby
time by CRuby time. A value above 1 means blood-ruby took longer.

{times(cold)}

## Repeated work

Median milliseconds per repetition over {batch['runs']} fresh processes after
{batch['warmup']} warm-up round{'' if batch['warmup'] == 1 else 's'}. Each process parses the script once inside a
`{batch['repeat']}.times do ... end` loop and runs its body {batch['repeat']} times.
The numbers include a share of process startup, loop overhead and output.
The startup row here repeats only `puts 42` inside one process.

{times(batch)}

## Peak resident memory

Median peak RSS in MiB from {cold['rss_runs']} separate single-invocation runs
with GNU time. The figures include the interpreter, libraries, code and heap.

{memory(cold)}

{processor_times(cold, batch)}## Measurement details

[The harness](../tools/benchmark.py) checks every exit status and all output
bytes against [fixed expected results](../bench/expected.json), including warm-ups
and memory runs. It launches the programs directly, with stdin closed, stdout and
stderr captured, no Ruby options from the environment, and no JIT enabled.
One untimed verification precedes the warm-ups. Every round shuffles the order
of all runtime and program pairs with a seeded generator.

Times span process launch through exit as observed by the parent, including
parsing, output and cleanup. Filesystem caches are warm. Measurements share a
host with other processes. The results describe these builds and inputs on one
machine. The [single-run samples](single.json) and [batched samples](batch.json)
contain wall and CPU times for whole processes, memory readings in KiB, seeds and SHA-256
digests of the scripts and executables.
"""
    (RESULTS / "README.md").write_text(report)


if __name__ == "__main__":
    main()
