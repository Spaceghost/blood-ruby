"""Derive compatibility summaries from the complete per-file MSpec streams."""

from collections import Counter
from datetime import datetime, timezone
import json

GROUPS = ("language", "core", "library", "command_line")
LABELS = {"ruby": "CRuby", "blood-ruby": "Blood Ruby"}
STATUSES = ("complete", "load_error", "timeout", "signal", "runner")
VERDICTS = ("pass", "fail", "error", "skip")
COLUMNS = ("status", *VERDICTS, "expectations", "skips")


def counts(result):
    verdicts = Counter(row[1] for row in result.get("examples", []))
    if result["status"] not in STATUSES or not set(verdicts).issubset(VERDICTS):
        raise ValueError("Unknown MSpec status")
    return [result["status"], *(verdicts[v] for v in VERDICTS),
            sum(row[2] for row in result.get("examples", [])), result.get("skips", 0)]


def total(rows):
    tally = Counter({k: 0 for k in (*STATUSES, *COLUMNS[1:], "empty", "files")})
    for status, *values in rows:
        tally["files"] += 1
        tally[status] += 1
        tally.update(dict(zip(COLUMNS[1:], values)))
        if not any(values[:4]) and status == "complete":
            tally["empty"] += 1
    tally["incomplete"] = tally["files"] - tally["complete"]
    tally["executed"] = sum(tally[k] for k in ("pass", "fail", "error"))
    return dict(tally)


def passing(result):
    # Repeat descriptions are possible. Preserve their order within a file.
    seen = Counter()
    answer = set()
    if result["status"] == "complete":
        for name, verdict, expectations, _ in result["examples"]:
            seen[name] += 1
            if verdict == "pass" and expectations > 0:
                answer.add((name, seen[name], expectations))
    return answer


def matched(reference, candidate):
    return len(passing(reference) & passing(candidate))


def summarize(meta, results):
    if not results or not set(results).issubset(LABELS):
        raise ValueError("Missing or unknown runtime")
    keys = sorted(next(iter(results.values())))
    if not keys or any(sorted(files) != keys for files in results.values()):
        raise ValueError("Empty or inconsistent RubySpec inventory")
    versions = {}
    for engine, outcomes in results.items():
        version = {(r["version"], r["runtime"], r["mspec"]) for r in outcomes.values() if "version" in r}
        if not version:
            path, failure = next(iter(outcomes.items()))
            detail = failure.get("detail") or f"exit code {failure.get('code', 'unknown')}"
            raise ValueError(f"No MSpec report for {engine}. {path} ({failure['status']}): {detail[:300]}")
        if len(version) != 1:
            raise ValueError(f"Missing or mixed versions for {engine}")
        versions[engine] = dict(zip(("ruby", "runtime", "mspec"), version.pop()))
    if len({v["mspec"] for v in versions.values()}) != 1:
        raise ValueError("MSpec version mismatch")
    paired = len(results) == 2
    rows = {}
    for key in keys:
        row = {engine: counts(outcomes[key]) for engine, outcomes in results.items()}
        if paired:
            row["shared"] = matched(results["ruby"][key], results["blood-ruby"][key])
        rows[key] = row

    def aggregate(paths):
        stats = {engine: total(rows[k][engine] for k in paths) for engine in results}
        if paired:
            stats["shared"] = sum(rows[k]["shared"] for k in paths)
        return stats

    groups = {}
    for label in GROUPS + ("core/string", "core/array", "core/hash", "core/integer", "core/regexp", "core/thread"):
        subset = [k for k in keys if k.startswith(label + "/")]
        if subset:
            groups[label] = aggregate(subset)
    return {"utc": datetime.now(timezone.utc).isoformat(timespec="seconds"), **meta,
            "versions": versions, "summary": aggregate(keys), "groups": groups,
            "file_columns": COLUMNS, "files": rows}


def print_results(data, results):
    for engine, files in results.items():
        row = data["summary"][engine]
        print(f"{LABELS[engine]}  {row['pass']:,} pass  {row['fail']:,} fail  {row['error']:,} error  "
              f"{row['skip']:,} skipped examples  {row['expectations']:,} expectations  "
              f"{row['incomplete']:,}/{row['files']:,} incomplete files")
        if len(files) <= 12:
            for path, result in sorted(files.items()):
                print(f"  {path}  {result['status']}")
                if "detail" in result:
                    print("   ", result["detail"].splitlines()[:1])
                for where, detail in result.get("errors", [])[:5]:
                    print("   ", where, detail)
                for name, verdict, _, info in result.get("examples", []):
                    if verdict in ("fail", "error"):
                        print(f"    {verdict}  {name}  {info}")
    if "shared" in data["summary"]:
        print(f"{data['summary']['shared']:,} shared passes with equal expectation counts")


def markdown(data):
    sources, summary, versions = data["sources"], data["summary"], data["versions"]
    links = " and ".join(f"[ruby/{k} `{v['commit'][:9]}`](https://github.com/ruby/{k}/tree/{v['commit']})"
                         for k, v in sources.items())

    def line(group, stats, engine):
        r = stats[engine]
        return (f"| {group} | {LABELS[engine]} | {r['files']:,} | {r['pass']:,} | {r['fail']:,} | "
                f"{r['error']:,} | {r['skip']:,} | {r['incomplete']:,} |")

    results = "\n".join(line(k, stats, e) for k, stats in [
        *((group, data["groups"][group]) for group in GROUPS), ("**Total**", summary)] for e in LABELS)
    detail = "\n".join(
        f"| {LABELS[e]} | {r['load_error']:,} | {r['runner']:,} | {r['timeout']:,} | {r['signal']:,} | "
        f"{r['empty']:,} | {r['expectations']:,} |" for e, r in ((e, summary[e]) for e in LABELS))
    focus = "\n".join(
        f"| `{k}` | {r['ruby']['pass']:,} | {r['blood-ruby']['pass']:,} | {r['shared']:,} |"
        for k, r in data["groups"].items() if k.startswith("core/"))
    return f"""# RubySpec results

[Per-file counts](rubyspec.json) · [Run the suite](../tools/rubyspec/README.md) · [Bootstrap checks](README.md)

On {data['utc'][:10]} UTC, Blood Ruby {versions['blood-ruby']['runtime']} passed **{summary['blood-ruby']['pass']:,} examples** across a scan
of {summary['ruby']['files']:,} upstream files. **{summary['shared']:,} examples** passed on both engines
in complete files with the same description, occurrence and number of expectations.
This stricter count can exclude generated names and implementation-specific behavior.

The run uses {links}. Both engines run the same files through MSpec {versions['ruby']['mspec']}.
CRuby {versions['ruby']['ruby']} is the reference for Blood Ruby's Ruby {versions['blood-ruby']['ruby']} target.
The [raw counts](rubyspec.json) identify each file, the tested executable, harness and container by digest.

| Suite | Engine | Files | Pass | Fail | Error | Skipped | Incomplete files |
|---|---|---:|---:|---:|---:|---:|---:|
{results}

Pass, fail, error and skipped count **examples**. Failure means an expectation failed or was missing.
Error means an exception escaped the example or its setup or teardown. A skip or an unimplemented
example receives no pass. MSpec applies its version and platform guards, so the two engines can
run different numbers of examples. Examples reported before a file-level error remain in the totals.
No percentage of full Ruby compatibility follows from these counts.

## File outcomes

| Engine | Outside-example errors | Runner errors | Timeouts | Signals | Empty complete files | Expectations |
|---|---:|---:|---:|---:|---:|---:|
{detail}

The first four columns sum to incomplete files. These include load or parse errors, errors in
shared setup, missing or inconsistent event streams, wall timeouts and processes stopped by
signals. An empty complete file emitted no examples, often because of a guard.

## Selected core directories

| Directory | CRuby passes | Blood Ruby passes | Shared passes |
|---|---:|---:|---:|
{focus}

Each file runs in a fresh process with a {data['timeout']}-second limit in a network-disabled,
read-only Linux container. Some specs need unavailable OS features, subprocesses, writable
fixtures or optional libraries. The run covers language, core, standard library and command
line. The separate security and optional suites are outside its scope.
"""


def publish(data, directory):
    (directory / "rubyspec.md").write_text(markdown(data))
    (directory / "rubyspec.json").write_text(json.dumps(data, separators=(",", ":")) + "\n")
