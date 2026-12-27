#!/usr/bin/env python3
"""Validate the Redmine runs and publish raw samples plus their medians."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
from itertools import permutations
import json
from pathlib import Path
import re
from statistics import median
import subprocess

ROOT = Path(__file__).resolve().parents[2]
RESULTS = ROOT / "results"
MODES = ("stock", "adapter")
REQUEST_ORDER = (
    ("stock", "text", "adapter", "yaml"),
    ("text", "yaml", "stock", "adapter"),
    ("yaml", "adapter", "text", "stock"),
    ("adapter", "stock", "yaml", "text"),
)
ROUNDS = 7


def verify(ok, reason):
    if not ok:
        raise ValueError(reason)


def read(path):
    return json.loads(path.read_text())


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def tests(log):
    text = log.read_text()
    m = re.search(r"^(\d+) runs, (\d+) assertions, 0 failures, 0 errors, (\d+) skips", text, re.M)
    verify(m, f"Incomplete or failing test run in {log}")
    count, assertions, skips = map(int, m.groups())
    names = sorted(re.findall(r"^Skipped:\n(\S+) \[", text, re.M))
    # A deprecation warning can separate the test name from its duration.
    verified = sorted(re.findall(r"^(\S+#\S+) = ", text, re.M))
    verify(len(re.findall(r"[\d.]+ s = [S.]$", text, re.M)) == count, "Missing test outcomes")
    verify(len(names) == skips and count > 0 and len(verified) == count, f"Missing verbose tests in {log}")
    return dict(tests=count, assertions=assertions, failures=0, errors=0, skipped=names,
                cases_sha256=sha256("\n".join(verified).encode()).hexdigest())


def series_cpu(readings, runs, rounds, iterations):
    if not readings:
        return {}
    verify(len(readings) == runs and all(type(n) is int and n > 0 for n in readings),
           "Incomplete main-thread CPU sample")
    return {"cpu_us": median(readings) / rounds / iterations / 1000}


def warm_cpu_report(data):
    direct = data["summary"]["direct"]
    if "cpu_us" not in next(iter(direct.values()))["ruby"]:
        return ""
    keys = ["ruby", "blood-ruby", "blood-ruby+adapter"]
    titles = ["CRuby", "Blood Ruby", "VM + adapter"]
    if data.get("previous"):
        keys.insert(1, "previous")
        titles.insert(1, "Previous VM")
    rows = [
        "### CPU time after warmup", "",
        "Median main-thread CPU microseconds per call. One pair of reads from the",
        "[Linux scheduler counter](https://docs.kernel.org/scheduler/sched-stats.html#proc-pid-schedstat)",
        "spans all nine loops in each of four processes. This includes the small",
        "loop and checking overhead between samples. Reading once per process",
        "reduces the impact of scheduler accounting intervals. The elapsed times",
        "above use the monotonic clock around each loop and include scheduling delays.",
        "",
        "| Task | " + " | ".join(titles) + " |",
        "|---|" + "---:|" * len(keys),
    ]
    for name, values in direct.items():
        cells = [f"{values[key]['cpu_us']:.3f}" if key in values else "—" for key in keys]
        rows.append(f"| {name} | " + " | ".join(cells) + " |")
    return "\n".join(rows) + "\n\n"


def controller_summary(run, previous=None, *, database=False):
    legacy = "previous_preloads" not in run
    preloads = ["rubygems", "monitor", "blood_ruby/concurrent_map"]
    modes = ["ruby", "blood-ruby"]
    if not legacy:
        release = (0, 0)
        if previous:
            release = tuple(map(int, previous["version"].split()[1].split(".")[:2]))
        if release >= (0, 12):
            modes.insert(1, "previous")
        verify(run["previous_preloads"] == (preloads if release == (0, 12) else []),
               "Unexpected previous controller preloads")
    orders = ([list(group) for group in permutations(modes)] if len(modes) == 3
              else [modes, modes[::-1], modes[::-1], modes])
    verify(run["warm_order"] == orders, "Unbalanced controller process order")
    verify(run["processes"].keys() == set(modes) and run["rounds"] >= 3 and run["iterations"] == (32 if database else 128)
           and run["warmup"] == 16, "Incomplete controller run")
    verify(run["blood_preloads"] == (preloads if legacy else []), "Unexpected controller preloads")
    verify(not run.get("cpu_ns") or set(run["cpu_ns"]) == set(modes), "Unexpected controller CPU series")
    body = '{"id":42,"status":"open"}'
    if database:
        rows = [[1, "Cannot print recipes", "New"], [2, "Add ingredients categories", "Assigned"],
                [3, "Error 281 when updating a recipe", "New"], [7, "Issue due today", "New"]]
        body = json.dumps(rows, separators=(",", ":"))
    verify(json.loads(run["output"]) == [200, "application/json; charset=utf-8", body],
           "Unexpected controller response")
    result = {}
    for mode, batches in run["processes"].items():
        verify(len(batches) == len(orders) and all(len(samples) == run["rounds"] for samples in batches)
               and all(isinstance(t, int) and t > 0 for samples in batches for t in samples),
               "Incomplete controller timing")
        result[mode] = {"call_us": median(t for samples in batches for t in samples) / run["iterations"] / 1000}
        result[mode].update(series_cpu(run.get("cpu_ns", {}).get(mode), len(batches), run["rounds"], run["iterations"]))
    verify(len({len(r) for r in result.values()}) == 1, "Missing controller CPU samples")
    return result


def database_summary(data):
    libraries = data["sqlite"]["library"]
    verify(set(libraries) == {"ruby", "blood-ruby"} and
           all(v["gem"] == "2.5.0" and v["sqlite"] for v in libraries.values()), "Unexpected sqlite3 driver")
    verify(data["sqlite"]["rows"] and len(data["records"]["rows"]) == 3, "Missing database checks")
    issues = data["issues"]
    verify(issues.get("previous_preloads") == [] and set(issues["cpu_ns"]) == set(libraries),
           "Missing database CPU or startup observations")
    return controller_summary(issues, database=True)


def database_report(data):
    if "database" not in data:
        return ""
    db = data["database"]
    result = database_summary(db)
    ref, blood = result["ruby"], result["blood-ruby"]
    sample = db["issues"]
    library = db["sqlite"]["library"]
    return f"""### Four open issues from SQLite

The [read-only endpoint](../tools/rails/open_issues.rb) parses a project filter,
joins issues to statuses and projects with Active Record, then encodes four
Redmine fixture rows as JSON. Both engines returned HTTP 200 and identical
response bytes. It uses local models without booting the whole app or loading
the ActiveSupport accelerator.

| Time per warm request | CRuby | Blood Ruby | Blood Ruby / CRuby |
|---|---:|---:|---:|
| Wall (µs) | {ref["call_us"]:.2f} | {blood["call_us"]:.2f} | {blood["call_us"]/ref["call_us"]:.2f}× |
| CPU (µs) | {ref["cpu_us"]:.2f} | {blood["cpu_us"]:.2f} | {blood["cpu_us"]/ref["cpu_us"]:.2f}× |

Each runtime ran in four processes. After {sample["warmup"]} warmup requests,
each process timed {sample["rounds"]} groups of {sample["iterations"]} requests.
Wall time uses the median group. CPU time uses the median of the main-thread
totals divided by the timed request count. Both used sqlite3 2.5.0, linked to
SQLite {library["ruby"]["sqlite"]} on CRuby and {library["blood-ruby"]["sqlite"]}
on Blood Ruby. The separate database checks also matched for bindings, schema
changes, transactions and association writes.

"""


def controller_report(data):
    if not (row := data["summary"].get("controller")):
        return ""
    sample = data["samples"]["controller"]
    cpu = ""
    if "cpu_us" in row["ruby"]:
        cpu = (f"Main-thread CPU time was {row['ruby']['cpu_us']:.2f} µs per request on CRuby "
               f"and {row['blood-ruby']['cpu_us']:.2f} µs on Blood Ruby. ")
    startup = ("Blood Ruby preloads RubyGems, Monitor and its concurrent map adapter."
               if sample["blood_preloads"] else
               "Blood Ruby requires Rails directly. RubyGems loads on demand and the synchronized map fix activates with concurrent-ruby 1.3.8.")
    pair = ""
    order = "alternating which runs first in each pair"
    if "previous" in row:
        order = "using each possible process order once"
        prior = row["previous"]
        delta = (row["blood-ruby"]["call_us"] / prior["call_us"] - 1) * 100
        pair = f"\n\nThe same request took **{prior['call_us']:.2f} µs** in `{data['previous']['version']}` ({delta:+.1f}% change in the current build)."
        if "cpu_us" in prior:
            pair += f" Its CPU time was {prior['cpu_us']:.2f} µs."
        if sample["previous_preloads"]:
            pair += " The previous build preloaded RubyGems, Monitor and the map adapter before warmup."
    return f"""### One Rails JSON request

A fresh Rack environment goes through [ActionController::Metal](../tools/rails/controller.rb).
The controller reads a nested query and returns HTTP 200 with `{{"id":42,"status":"open"}}`.
Each timed call checks the status, content type and response body. CRuby took
**{row["ruby"]["call_us"]:.2f} µs** per request and Blood Ruby took **{row["blood-ruby"]["call_us"]:.2f} µs**.
{cpu}{startup} The ActiveSupport accelerator stays off in every process.
This endpoint has no templates, database or Redmine boot.{pair}

Each runtime starts {len(sample["warm_order"])} times, {order}. Each process
warms up for {sample["warmup"]} requests, then times {sample["rounds"]} groups of
{sample["iterations"]}.

"""


def direct_summary(probe):
    rows = {}
    if probe.get("previous"):
        previous = probe["previous"]
        verify(re.fullmatch(r"[0-9a-f]{64}", previous["sha256"]) and previous["sha256"] != probe["binary_sha256"] and
               previous["version"].startswith("blood-ruby "), "Invalid previous runtime")
    for name, result in probe["direct"].items():
        verify(result["output"] and result["iterations"] > 0, f"No output from {name}")
        row = rows[name] = {}
        modes = {"ruby", "blood-ruby"}
        if probe.get("previous"):
            modes.add("previous")
        if name in ("text", "inflector", "keys"):
            modes.add("blood-ruby+adapter")
        verify(result["processes"].keys() == modes, f"Missing runner for {name}")
        order = result.get("warm_order")
        if order is not None:
            verify(len(order) == 4 and all(len(r) == len(modes) and set(r) == modes for r in order)
                   and order[0] == order[1][::-1] and order[2] == order[3][::-1]
                   and order[0][0] != order[2][0], f"Unbalanced warm process order for {name}")
        else:
            verify(not probe.get("previous"), "Missing warm process order")
        runs = len(order) if order else 2
        for mode in sorted(modes):
            samples = result["processes"][mode]
            verify(len(samples["loops_ns"]) == runs * len(samples["process_ns"]) >= runs * 3
                   and all(t > 0 for t in samples["loops_ns"] + samples["process_ns"]), "Incomplete direct run")
            row[mode] = {
                "process_ms": median(samples["process_ns"]) / 1e6,
                "call_us": median(samples["loops_ns"]) / result["iterations"] / 1000,
                **series_cpu(samples.get("cpu_ns"), runs, len(samples["process_ns"]), result["iterations"]),
            }
    verify(len({len(x) for row in rows.values() for x in row.values()}) <= 1, "Missing warm CPU samples")
    return rows


def replay_summary(replays):
    rows = {}
    verify(replays["stock"] and replays["stock"].keys() == replays["adapter"].keys(), "Different replays")
    for method, before in replays["stock"].items():
        after = replays["adapter"][method]
        for key in ("calls", "unique", "repeats", "inputs_sha256", "outputs_sha256"):
            verify(before[key] == after[key], f"{key} mismatch in {method}")
        row = rows[method] = {"calls": before["calls"]}
        for mode, data in zip(MODES, (before, after)):
            n = data["calls"] * data["repeats"]
            verify(n > 0 and len(data["ns"]) == len(data["allocations"]) == 7 and
                   all(type(t) is int and t > 0 for t in data["ns"]) and
                   all(type(n) is int and n >= 0 for n in data["allocations"]), f"Invalid {method} samples")
            row[mode] = {"ns": median(data["ns"]) / n, "allocations": median(data["allocations"]) / n}
        row["speedup"] = row["stock"]["ns"] / row["adapter"]["ns"]
    return rows


def attribute_summary(data):
    calls, hits, repeats = (data[k] for k in ("calls", "hits", "repeats"))
    verify(all(type(i) is int for i in (calls, hits, repeats)) and 0 < hits <= calls and
           repeats == (20_000 + calls - 1) // calls, "Incomplete Action View replay")
    rows = {"calls": calls, "hits": hits}
    modes = ("stock", "tags", "adapter")
    verify(set(data["runs"]) == set(modes), "Missing Action View selection")
    for mode in modes:
        raw = data["runs"][mode]
        verify(set(raw) == {"ns", "allocations"} and all(len(seq) == 6 and
               all(type(x) is int and x > 0 for x in seq) for seq in raw.values()),
               f"Incomplete Action View samples for {mode}")
        row = rows[mode] = {k: median(values) / (calls * repeats) for k, values in raw.items()}
        row["speedup"] = rows["stock"]["ns"] / row["ns"]
    return rows


def attributes_report(data):
    if not (rows := data["summary"].get("attributes")):
        return ""
    lines = ["### Action View attribute rendering", "",
             f"[Replaying the same options](../tools/rails/tag_replay.rb) across six routes produced "
             f"**{rows['calls']:,}** results identical to the original Rails render. "
             f"The Blood implementation handled **{rows['hits']:,}** of them. "
             "Rails handled the rest, including any attribute requiring escaping.", "",
             "The replay retains the original objects in memory. It checks output bytes, encoding, class, "
             "mutability and HTML safety before and after each sample. Each selection runs once in all six "
             "possible orders in one process. Medians cover at least 20,000 calls per sample.", "",
             "| Selection | ns/call | Objects/call | Speedup |", "|---|---:|---:|---:|"]
    for key, label in (("stock", "Rails"), ("tags", "Only `tag_options`"), ("adapter", "Full adapter")):
        val = rows[key]
        lines.append(f"| {label} | {val['ns']:.0f} | {val['allocations']:.2f} | {val['speedup']:.2f}× |")
    return "\n".join(lines) + "\n\n"


def request_summary(runs, cycles=1):
    first = runs["stock"][0]
    keys = list(first["signatures"])
    verify(len(keys) == 6 and all(s[0] == 200 for s in first["signatures"].values()), "Missing HTTP 200")
    results = {}
    modes = set(REQUEST_ORDER[0])
    verify(set(runs) == modes, "Missing request modes")
    methods = runs["text"][0]["enabled"]
    verify(len(methods) == len(set(methods)) > 0 and "yaml" not in methods, "Invalid text selection")
    selections = {"stock": [], "text": methods, "yaml": ["yaml"], "adapter": methods + ["yaml"]}
    trace = first["yaml"]
    verify(trace["dumps"] > 0 and len(trace["sha256"]) == 64, "Missing YAML trace")
    seen = set()
    for mode, blocks in runs.items():
        verify(len(blocks) == len(REQUEST_ORDER) * cycles, "Missing process")
        for i, block in enumerate(blocks):
            # A partial rerun can leave just one slot from an older rotation.
            digest = sha256(json.dumps(block, sort_keys=True).encode()).digest()
            verify(digest not in seen, f"Duplicate {mode} process in Redmine measurements")
            seen.add(digest)
            index = i % len(REQUEST_ORDER)
            verify(block["slot"] == REQUEST_ORDER[index].index(mode) and
                   block["seed"] == 27182 + index, "Unbalanced request order")
            verify(block["enabled"] == selections[mode], f"Wrong active methods for {mode}")
            verify(block["psych"] == "5.2.2", "Wrong Psych version")
            yaml = block["yaml"]
            lookups = 0 if mode in ("yaml", "adapter") else trace["dumps"]
            verify(yaml["dumps"] == trace["dumps"] and yaml["sha256"] == trace["sha256"],
                   "YAML output changed")
            verify(yaml["stringio_requires"] == lookups, f"Unexpected StringIO lookups in {mode}")
            verify(block["mode"] == mode, "Wrong request mode")
            for name in ("ruby", "redmine", "rails", "sqlite", "fixtures", "signatures"):
                verify(first[name] == block[name], f"Request mismatch in {name}")
            verify(set(keys) == block["samples"].keys(), "Route mismatch")
            verify(type(block["boot_ns"]) is int and block["boot_ns"] > 0, "Invalid boot time")
            for item in block["samples"].values():
                verify(len(item["ns"]) == len(item["allocations"]) == ROUNDS and
                       all(type(t) is int and t > 0 for t in item["ns"]) and
                       all(type(n) is int and n >= 0 for n in item["allocations"]), "Invalid route samples")
        totals = [sum(b["samples"][path]["ns"][i] for path in keys) for b in blocks for i in range(ROUNDS)]
        results[mode] = {
            "boot_ms": median(b["boot_ns"] for b in blocks) / 1e6,
            "six_pages_ms": median(totals) / 1e6,
            "process_medians_ms": [median(totals[i:i + ROUNDS]) / 1e6 for i in range(0, len(totals), ROUNDS)],
            "yaml": blocks[0]["yaml"],
            "pages": {
                path: {
                    "ms": median(t for b in blocks for t in b["samples"][path]["ns"]) / 1e6,
                    "allocations": median(t for b in blocks for t in b["samples"][path]["allocations"]),
                } for path in keys
            },
        }
    return results


def pool_requests(reports):
    """Pool repeated complete measurements, keeping every process sample."""
    verify(len(reports) >= 2, "Need at least two complete measurements")
    first = reports[0]
    requests = {key: [] for key in first["samples"]["requests"]}
    cycles = []
    for data in reports:
        for key in ("cpu", "cpu_model", "sha256", "gems", "lock_sha256", "versions"):
            verify(data[key] == first[key], f"Cannot pool different {key}")
        verify(data.get("previous") == first.get("previous"), "Different previous interpreter")
        for name, summarize in (("replay", replay_summary), ("attributes", attribute_summary)):
            present = name in first["samples"]
            verify((name in data["samples"]) == (name in data["summary"]) == present,
                   f"Missing {name} capture or summary")
            if present:
                verify(summarize(data["samples"][name]) == data["summary"][name],
                       f"{name} summary does not match samples")
        runs = data["samples"]["requests"]
        values = request_summary(runs)
        verify(values == data["summary"]["requests"], "Request summary does not match samples")
        cycles.append({"utc": data["utc"], "six_pages_ms": {k: v["six_pages_ms"] for k, v in values.items()}})
        for key in requests:
            requests[key].extend(runs[key])
    # Page timings use every process. Replays use the first capture, and the
    # independent interpreter experiment comes from the final verified probe.
    final = reports[-1]
    pooled = request_summary(requests, cycles=len(cycles))
    summary = {**final["summary"], "requests": pooled}
    samples = {**final["samples"], "requests": requests}
    for name in ("replay", "attributes"):
        if name in first["samples"]:
            summary[name] = first["summary"][name]
            samples[name] = first["samples"][name]
            samples["additional_" + ("replays" if name == "replay" else name)] = [
                r["samples"][name] for r in reports[1:]
            ]
    return {**final, "request_cycles": cycles, "summary": summary, "samples": samples}


def cycle_table(data):
    if "request_cycles" not in data:
        return ""
    lines = ["", "Six-page medians for each complete rotation, in milliseconds.",
             "All rotations contribute equally to the pooled timings above.", "",
             "| Run (UTC) | Stock | No YAML patch | YAML only | Full adapter | Change vs stock |",
             "|---|---:|---:|---:|---:|---:|"]
    for cycle in data["request_cycles"]:
        ms = cycle["six_pages_ms"]
        change = 100 * (ms["adapter"] / ms["stock"] - 1)
        lines.append(f"| {cycle['utc']} | {ms['stock']:.2f} | {ms['text']:.2f} | "
                     f"{ms['yaml']:.2f} | {ms['adapter']:.2f} | {change:+.1f}% |")
    return "\n".join(lines) + "\n"


def verify_stage(directory, stage, cpu):
    marker = directory / f"{stage}.cpu"
    value = marker.read_text().strip() if marker.is_file() else ""
    verify(value.isdecimal(), f"Missing or incomplete {stage} run")
    verify(int(value) == cpu, f"CPU mismatch in {stage}")


def collect(directory, cpu):
    for key in ("probe", "measure"):
        verify_stage(directory, key, cpu)
    builds = (directory / "tests.sha256").read_text()
    for stage in ("measure", "probe"):
        verify((directory / f"{stage}.sha256").read_text() == builds, f"Different gem builds under test and {stage}")
    gems = {}
    for line in builds.splitlines():
        checksum, path = line.split()
        name = Path(path).name
        verify(digest(ROOT / "pkg" / "components" / name) == checksum, f"Stale local {name}")
        gems[name] = checksum
    runs = {mode: [read(directory / f"requests-{mode}-{i}.json") for i in range(len(REQUEST_ORDER))]
            for mode in ("stock", "text", "yaml", "adapter")}
    replay = {mode: read(directory / f"replay-{mode}.json") for mode in MODES}
    attributes = read(directory / "attributes.json")
    suite = {mode: tests(directory / f"{mode}.log") for mode in MODES}
    verify(suite["stock"] == suite["adapter"], "Stock and adapter tests or skips differ")
    probe = read(directory / "probe.json")
    for name in ("active_support", "rails_stack", "inflector", "gzip", "concurrent_map", "rouge"):
        verify(probe["load"][name]["match"], f"Failed Rails load probe {name}")
    verify(probe["decimal"]["rows"] == 11 and len(probe["decimal"]["output_sha256"]) == 64,
           "Incomplete BigDecimal comparison")
    verify(probe["installed"]["methods"] == 31 and probe["installed"]["observations"] == 194 and
           len(probe["installed"]["sha256"]) == 64, "Incomplete installed adapter comparison")
    verify(probe["inflections"]["modes"] == list(MODES) and
           probe["inflections"]["comparisons"] == probe["inflections"]["inputs"] * 13 > 0,
           "Incomplete direct inflector comparisons")
    single = read(RESULTS / "single.json")
    verify(probe["binary_sha256"] == digest(ROOT / "bin/blood-ruby") ==
           single["executables_sha256"]["blood-ruby"], "Rerun the direct probe and four-way benchmarks on the same binary")
    verify(probe["ruby"] == runs["stock"][0]["ruby"], "Different CRuby versions")
    deep_test = (directory / "deep-keys.log").read_text().strip()
    verify(deep_test == "2132 key comparisons passed, plus identity, selection and override checks",
           "Missing installed nested key comparison")
    duplicate_test = (directory / "deep-dup.log").read_text().strip()
    verify(duplicate_test == "Hash deep_dup matches defaults, identity, key order, mutable copies, GC, hooks and restoration",
           "Missing installed deep_dup comparison")
    query_test = (directory / "query.log").read_text().strip()
    verify(query_test == "1040 query comparisons passed, plus dispatch, GC, selection and custom escaping",
           "Missing installed query comparison")
    transliteration = (directory / "transliteration.log").read_text().splitlines()
    verify(len(transliteration) == 2 and
           re.fullmatch(r"[1-9][0-9]* of 69812 direct inputs accelerated, all matched the host", transliteration[0]) and
           int(transliteration[0].split()[0]) <= 69812 and
           transliteration[1] == "932 Rails and I18n samples matched in four installation states",
           "Missing installed transliteration comparison")
    yaml_test = (directory / "yaml-emitter.log").read_text().strip()
    verify(yaml_test == "813 YAML comparisons passed (Psych 5.2.2, stream optimization on)",
           "Missing installed YAML comparison")
    action_view = (directory / "action-view.log").read_text().strip()
    verify(action_view == "5112 Action View attribute cases matched in three installation states",
           "Missing Action View comparison")
    interpolation = (directory / "interpolation.log").read_text().strip()
    verify(interpolation == "1269 I18n interpolation samples matched in four installation states",
           "Missing I18n interpolation comparison")
    comparison = int((directory / "parity.log").read_text().split()[0])
    verify(comparison > 0, "No adapter parity checks")
    database = {}
    if (directory / "database.json").is_file() or (directory / "database.cpu").is_file():
        verify_stage(directory, "database", cpu)
        db = read(directory / "database.json")
        verify(db["ruby"] == probe["ruby"] and
               db["binary_sha256"] == probe["binary_sha256"], "Rerun database on the same CPU and interpreters")
        database = {"database": db, "database_summary": database_summary(db)}
    revision = subprocess.check_output(
        ["git", "log", "-1", "--format=%H", "--", "src", "package.blood", "package.lock"], cwd=ROOT, text=True
    ).strip() if (ROOT / ".git").exists() else None
    return {
        "utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        **database,
        "runtime_commit": revision, "sha256": probe["binary_sha256"], "cpu": cpu, "cpu_model": single["cpu_model"],
        "gems": gems, "lock_sha256": digest(ROOT / "tools/rails/Redmine.lock"),
        **({"previous": probe["previous"]} if probe.get("previous") else {}),
        "versions": {k: runs["stock"][0][k] for k in ("ruby", "redmine", "rails", "sqlite", "fixtures", "psych")},
        "parser": probe["parser"], "load": probe["load"], "installed": probe["installed"], "inflections": probe["inflections"],
        "locales": probe["locales"], "decimal": probe["decimal"], "tests": suite, "comparisons": comparison, "yaml_test": yaml_test,
        "deep_test": deep_test, "duplicate_test": duplicate_test, "query_test": query_test,
        "transliteration_test": transliteration, "interpolation_test": interpolation, "action_view_test": action_view,
        "summary": {"controller": controller_summary(probe["controller"], probe.get("previous")), "attributes": attribute_summary(attributes), "direct": direct_summary(probe), "replay": replay_summary(replay), "requests": request_summary(runs)},
        "samples": {"controller": probe["controller"], "attributes": attributes, "direct": probe["direct"], "replay": replay, "requests": runs},
    }


def decimal_report(data):
    if not (decimal := data.get("decimal")):
        return ""
    return (f"The [decimal comparison](../tools/rails/decimal.rb) uses the bundle's **BigDecimal {decimal['version']}** "
            "and ActiveSupport conversions. Blood Ruby matched CRuby using both the shared bundle and "
            "a fresh local installation. The engines produced identical bytes for "
            f"{decimal['rows']} rows covering prices, rounding, coercion, special values, quotient types, "
            "formatting, powers and square roots.\n\n")


def locale_report(data):
    if not (locales := data.get("locales")):
        return ""
    return (f"The [YAML comparison](../tools/rails/locales.rb) loads all **{locales['files']:,} Redmine locale files** "
            f"on each engine. It checks the order and nesting of {locales['keys']:,} keys and the types and "
            f"bytes of {locales['values']:,} scalar values. The two outputs match byte for byte.\n\n")


def vm_comparison(data):
    if not data.get("previous"):
        return ""
    previous = data["previous"]
    lines = [
        "### Change from the previous interpreter",
        "",
        f"Each task also ran on `{previous['version']}` using the same Ruby files and CPU.",
        "Both standalone VMs returned the same answers as CRuby. Negative changes mean less time per call.",
        "",
        "| Task | Previous µs | Current µs | Time change |",
        "|---|---:|---:|---:|",
    ]
    for name, row in data["summary"]["direct"].items():
        before = row["previous"]["call_us"]
        after = row["blood-ruby"]["call_us"]
        lines.append(f"| {name} | {before:.3f} | {after:.3f} | {(after / before - 1) * 100:+.1f}% |")
    return "\n".join(lines) + "\n\n"


def markdown(data):
    v, summary = data["versions"], data["summary"]
    tests = data["tests"]["adapter"]
    rev = data["runtime_commit"]
    commit = f"[`{rev[:7]}`](https://github.com/Spaceghost/blood-ruby/commit/{rev})" if rev else "local build"
    corpora = {"activesupport": "Active Support", "railties": "Railties", "redmine": "Redmine",
               "installed_gems": "Installed gem libraries"}
    scan = "\n".join(f"| {corpora.get(k, k)} | {v['blood_ruby']} / {v['ruby']} | {len(v['non_ruby'])} |" for k, v in data["parser"].items())
    automatic_map = "redmine_without_map" in data["load"]
    startup = ("requires Rails directly" if automatic_map else "preloads RubyGems, Monitor and the map adapter")
    map_check = ("The default run applies the synchronized read fix for concurrent-ruby 1.3.8. "
                 "The second Redmine boot disables it with `BLOOD_RUBY_CONCURRENT_MAP=0`." if automatic_map else
                 "The second Redmine boot explicitly loads `blood_ruby/concurrent_map` after the application's boot file.")
    names = {"active_support": "ActiveSupport, all core extensions",
             "rails_stack": "Rails" if automatic_map else "Rails with the map adapter",
             "redmine_without_map": "Redmine without native adapters or the map fix",
             "redmine": "Redmine without native adapters" if automatic_map else "Redmine, stock", "redmine_map": "Redmine, map adapter",
             "concurrent_map": "Concurrent::Map, map adapter", "gzip": "ActiveSupport::Gzip",
             "inflector": "ActiveSupport::Inflector", "rouge": "Rouge Ruby to HTML"}
    boot = "\n".join(f"- **{names.get(k, k)}** " + ("returned the reference output." if item["match"] else
                     f"stopped at `{item['error'] or 'unexpected output'}`.") for k, item in data["load"].items())
    warm = "\n".join(
        f"| {k} | {r['ruby']['process_ms']:.3f} | {r['blood-ruby']['process_ms']:.3f} | "
        f"{r['ruby']['call_us']:.3f} | {r['blood-ruby']['call_us']:.3f} |"
        for k, r in summary["direct"].items())
    accelerated = "\n".join(
        f"| {k} | {r['blood-ruby']['process_ms']:.3f} | {r['blood-ruby+adapter']['process_ms']:.3f} | "
        f"{r['blood-ruby']['call_us']:.3f} | {r['blood-ruby+adapter']['call_us']:.3f} | "
        f"{r['blood-ruby']['call_us'] / r['blood-ruby+adapter']['call_us']:.2f}× |"
        for k, r in summary["direct"].items() if "blood-ruby+adapter" in r)
    replay = "\n".join(
        f"| `{k}` | {r['calls']} | {r['stock']['ns']:.0f} | {r['adapter']['ns']:.0f} | {r['speedup']:.2f}× | "
        f"{r['stock']['allocations']:.2f} → {r['adapter']['allocations']:.2f} |"
        for k, r in summary["replay"].items())
    stock, adapter = [summary["requests"][m] for m in MODES]
    processes = len(stock["process_medians_ms"])
    observations = processes * ROUNDS
    pages = "\n".join(
        f"| `{path}` | {r['ms']:.2f} | {adapter['pages'][path]['ms']:.2f} |"
        for path, r in stock["pages"].items())
    names = {"stock": "Stock", "text": "Adapter without YAML", "yaml": "YAML only", "adapter": "Full adapter"}
    modes = "\n".join(
        f"| {names[mode]} | {run['boot_ms']:.2f} | {run['six_pages_ms']:.2f} | "
        f"{', '.join(f'{n:.2f}' for n in run['process_medians_ms'])} | {run['yaml']['stringio_requires']} |"
        for mode, run in summary["requests"].items())
    skipped = "\n".join(f"- `{s}`" for s in tests["skipped"])
    notes = "There was no overall page speedup in this run." if adapter["six_pages_ms"] >= stock["six_pages_ms"] else \
        "The adapter's median was lower in this run. Small differences can reflect run-to-run variation."
    artifacts = {"bin/blood-ruby": data["sha256"], **data["gems"], "tools/rails/Redmine.lock": data["lock_sha256"]}
    checksums = "\n".join(f"{digest}  {name}" for name, digest in artifacts.items())
    return f"""# Running Redmine with blood-ruby

Measured on {data['utc'][:10]} UTC on {data['cpu_model']}, logical CPU {data['cpu']}.
The standalone interpreter was built from {commit}. The ActiveSupport adapter was installed separately.
[Raw measurements](redmine.json) · [Reproduce the experiment](../tools/rails/README.md) · [Four-way comparison](README.md)

The app is [Redmine {v['redmine']}](https://www.redmine.org/projects/redmine/wiki/Download)
on Rails {v['rails']} and SQLite {v['sqlite']}. The reference is `{v['ruby']}`.
Tests use the app's own fixtures and run offline without a web server or external database.

<details>
<summary>Verify the interpreter, gems and Redmine bundle with SHA-256</summary>

```text
{checksums}
```

</details>

## Direct interpreter

{boot}

The load checks above run without the optional native adapters. For complete
requests with the adapters and the unmodified app tests, see the [six Redmine
pages](pages.md) and [controller and model test results](redmine-vm.json).
The small endpoints below isolate specific parts of Rails.

The [ActiveSupport check](../tools/rails/support.rb) requires `active_support/all` directly.
It checks nested hashes, date arithmetic, escaping and JSON conversion.
The [Rails check](../tools/rails/stack.rb) {startup}.
It validates a model, caches a value, observes a notification, converts dates across
daylight saving time, parses a nested query and casts values with Active Record.

{map_check}
The fix moves the default callback outside concurrent-ruby's non-reentrant lock.
The separate map check covers stored false and nil values, a missing key and a repeated
lookup. The gzip check runs Rails' wrapper on 11,000 bytes including UTF-8 and NUL,
then checks the encodings, length and full decompressed content on both engines.

Blood Ruby matched CRuby on **{data['inflections']['comparisons']:,} results in each mode**.
The [comparison script](../tools/rails/inflections.rb) calls 13 Rails inflector operations on
{data['inflections']['inputs']} model paths, fixture table names and class-name forms.
Both VMs ran unmodified Rails first. Blood Ruby repeated the checks with the two installed
gems enabled. The inflector timing below combines four naming calls per iteration.

A [separate install test](../tools/rails/vm-adapter.rb) matched all **{data['installed']['observations']} observations**
on stock CRuby. It checks exact output bytes and result classes before enabling all
{data['installed']['methods']} methods, with the adapter enabled, and again after disabling it.
The test also checks Unicode truncation, indentation, custom inflections, CGI form encoding and an ERB template.

{locale_report(data)}{decimal_report(data)}A syntax check compiles the file without loading its dependencies. Each denominator counts
files accepted by CRuby `-c`. The Redmine generator template containing ERB tags fails
that check and is excluded. The installed gem libraries include Active Support and
Railties, so their rows overlap.

| Corpus | Compiled by blood-ruby | Excluded by CRuby |
|---|---:|---:|
{scan}

Both interpreters run [the same workloads](../tools/rails/workload.rb) against the original
Redmine and ActiveSupport source files. The driver compares their answers before accepting
timings. CRuby runs with RubyGems disabled and no JIT. These are individual library calls.

| Workload | CRuby fresh ms | blood-ruby fresh ms | CRuby warm µs | blood-ruby warm µs |
|---|---:|---:|---:|---:|
{warm}

Fresh times include startup, source parsing, loading, one result, output and exit.
We discard the first run and report the median of nine subsequent runs in alternating order.
Warm times are medians of 36 samples from four processes, divided by loop count.
Each process warms up with ten calls. Only the loop runs inside the monotonic timer.

{controller_report(data)}{database_report(data)}{vm_comparison(data)}{warm_cpu_report(data)}### Installed gems on Blood Ruby

This experiment installs the same source packages in a fresh Blood Ruby gem directory.
The interpreter supplies the compiled Blood methods and loads the Ruby wrappers.
Fresh times include loading the gems. The final column compares warm calls within the
Blood Ruby VM.

| Workload | Stock fresh ms | Adapter fresh ms | Stock warm µs | Adapter warm µs | Warm speedup |
|---|---:|---:|---:|---:|---:|
{accelerated}

## CRuby with an opt-in Blood component

The [two preview gems](../docs/components.md) replace selected ActiveSupport operations
inside CRuby. Both configurations ran **{tests['tests']:,} tests and {tests['assertions']:,} assertions**
with zero failures, zero errors and {len(tests['skipped'])} identical skips. The adapter
also passed {data['comparisons']:,} comparisons against the original methods.
[Key checks](../tools/test-deep-keys.rb) · {data['deep_test']}.
[Copy checks](../tools/test-deep-dup.rb) · {data['duplicate_test']}.
[Query checks](../tools/test-query.rb) · {data['query_test']}.
[Transliteration](../tools/test-transliteration.rb) · {data['transliteration_test'][0]}.
{data['transliteration_test'][1]}.
[Interpolation](../tools/test-interpolation.rb) · {data['interpolation_test']}.
[Action View](../tools/test-action-view.rb) · {data['action_view_test']}.

A separate boot and one request per route recorded real ActiveSupport inputs. We replayed
them in order, including duplicates, and verified matching input and output hashes.
For the naming methods we captured plain string arguments, including the options for
`camelize` and `humanize`. The string and ERB cases check subclasses, safe buffers,\nencodings, frozen state and receiver identity. [Separate fixtures](components.md) exercise the full adapter.
The table shows medians of seven samples with at least 20,000 operations per sample.

| Method | Calls in trace | Stock ns/call | Adapter ns/call | Speedup | Objects/call |
|---|---:|---:|---:|---:|---:|
{replay}

{attributes_report(data)}## End-to-end requests on CRuby

Each of {processes * 4} processes boots the unmodified app and warms all six routes. In each
16-process rotation, every configuration runs in each position once and follows
every other configuration once.
Within each group of four, the route order uses the same seven seeded shuffles.
All responses passed status, page title and HTML tag sequence checks. The check
allows dynamic form tokens, cookies and timestamps to differ.

| Configuration | Boot ms | Six pages ms | Individual process medians ms | StringIO requires |
|---|---:|---:|---|---:|
{modes}
{cycle_table(data)}
The StringIO column comes from an extra untimed round per process. Active Record
made **{stock['yaml']['dumps']} YAML writes** per round. All streams matched on
bytes, encoding and frozen state. The text configuration uses the defaults with
`yaml` disabled. The YAML-only configuration changes just the last stream write
in Psych {v['psych']}. It skips a redundant `require "stringio"` per dump.
It uses Psych's original emitter and leaves class permissions, aliases and
loading alone. Other Psych versions keep their own writer. The cost of the
extra lookup depends on the host, bundle and filesystem.

[Standalone YAML checks](../tools/test-yaml-emitter.rb) · {data['yaml_test']}.

| Median elapsed ms | Stock | With adapter |
|---|---:|---:|
| Boot | {stock['boot_ms']:.2f} | {adapter['boot_ms']:.2f} |
{pages}
| **Six-page round** | **{stock['six_pages_ms']:.2f}** | **{adapter['six_pages_ms']:.2f}** |

Each path has {observations} timed observations per configuration. The final row takes the median of
the {observations} round totals. {notes} A faster individual method may account for very little
of a request. This is a local, single-client experiment in the Rails test environment.

### Shared skips

{skipped}
"""


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("directory", type=Path, nargs="?")
    cli.add_argument("--cpu", type=int)
    cli.add_argument("--pool", nargs="+", type=Path, help="Combine complete Redmine JSON request measurements")
    opt = cli.parse_args()
    raw = RESULTS / "redmine.json"
    if opt.pool:
        if opt.directory or opt.cpu is not None:
            cli.error("--pool accepts only saved reports")
        report = pool_requests([read(path) for path in opt.pool])
        raw.write_text(json.dumps(report, indent=2) + "\n")
    elif opt.directory:
        report = collect(opt.directory, opt.cpu)
        raw.write_text(json.dumps(report, indent=2) + "\n")
    else:
        report = read(raw)
    (RESULTS / "redmine.md").write_text(markdown(report))
    print("Wrote results/redmine.md")
