"""Publish only MSpec descriptions, verdicts and expectation counts for the explorer."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path

from report import counts, matched

ROOT = Path(__file__).resolve().parents[2]
RESULTS = ROOT / "results"
DATA = RESULTS / "rubyspec-examples.json"
LICENSE = ROOT / "notices" / "RubySpec-LICENSE.txt"
ENGINES = ("blood-ruby", "ruby")
CHUNK = 128


def pair(runs):
    """Match the reporter's per-description occurrence numbers, including skips."""
    rows = {}
    for i, engine in enumerate(ENGINES):
        seen = Counter()
        for name, verdict, expectations, _ in runs[engine].get("examples", []):
            seen[name] += 1
            row = rows.setdefault((name, seen[name]), [name, seen[name], None, None])
            row[2 + i] = [verdict, expectations]
    return list(rows.values())


def validate(rows, expected):
    """Reconstruct both streams. Repeated descriptions must stay in occurrence order."""
    for path, table in rows.items():
        runs = {}
        for i, engine in enumerate(ENGINES):
            summary = expected[path][engine]
            seen = Counter()
            examples = []
            for name, occurrence, *values in table:
                if len(values) != 2 or values == [None, None]:
                    raise ValueError(f"Empty or malformed row in {path}")
                if values[i] is None:
                    continue
                verdict, count = values[i]
                seen[name] += 1
                if seen[name] != occurrence or type(count) is not int or count < 0:
                    raise ValueError(f"Invalid example in {path}")
                examples.append([name, verdict, count, ""])
            runs[engine] = dict(status=summary[0], examples=examples, skips=summary[-1])
            if counts(runs[engine]) != summary:
                raise ValueError(f"Unexpected {engine} totals in {path}")
        if matched(runs["ruby"], runs["blood-ruby"]) != expected[path]["shared"]:
            raise ValueError(f"Unexpected shared passes in {path}")
    if list(rows) != list(expected):
        raise ValueError("RubySpec file inventory or order changed")


def collect(source, report):
    if json.loads((source / "summary.json").read_bytes()) != report:
        raise ValueError("The per-example run does not match results/rubyspec.json")
    runs = {path: {} for path in report["files"]}
    with (source / "examples.jsonl").open(encoding="utf-8") as stream:
        for line in stream:
            engine, path, result = json.loads(line)
            if engine not in ENGINES or path not in runs or engine in runs[path]:
                raise ValueError(f"Unexpected result for {engine} in {path}")
            if counts(result) != report["files"][path][engine]:
                raise ValueError(f"Stream disagrees with report for {engine} in {path}")
            runs[path][engine] = result
    if not all(len(row) == 2 for row in runs.values()):
        raise ValueError("Missing engine results")
    return {path: pair(row) for path, row in runs.items()}


def encode(obj):
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--from-run", type=Path, help="Full paired run directory")
    mode.add_argument("--site", type=Path, help="Build lazy-loaded site data from checked-in results")
    mode.add_argument("--check", type=Path, help="Verify built data against the report")
    opts = parser.parse_args()
    raw = (RESULTS / "rubyspec.json").read_bytes()
    report = json.loads(raw)
    meta = dict(report_sha256=hashlib.sha256(raw).hexdigest(), utc=report["utc"],
                binary_sha256=report["binary_sha256"], spec=report["sources"]["spec"]["commit"],
                columns=["description", "occurrence", *ENGINES], license=LICENSE.read_text(encoding="utf-8"))
    if opts.from_run:
        rows = collect(opts.from_run, report)
        validate(rows, report["files"])
        # One line per spec file keeps changes local between releases.
        files = ",\n".join(encode(k) + ":" + encode(v) for k, v in rows.items())
        DATA.write_text(encode(meta)[:-1] + ',"files":{\n' + files + "\n}}\n", encoding="utf-8")
    else:
        data = json.loads(DATA.read_bytes())
        rows = data.pop("files")
        if data != meta:
            raise ValueError("Stale example data. Run examples.py --from-run on the measured pair.")
        validate(rows, report["files"])
        paths = list(rows)
        for start in range(0, len(paths), CHUNK):
            dest = (opts.site or opts.check) / f"spec-{start // CHUNK}.json"
            piece = {k: rows[k] for k in paths[start:start + CHUNK]}
            blob = (encode(dict(meta, files=piece)) + "\n").encode()
            if opts.site:
                dest.write_bytes(blob)
            elif dest.read_bytes() != blob:
                raise ValueError(f"Stale example data in {dest}")
    print(f"Validated {sum(map(len, rows.values())):,} paired or single-engine rows across {len(rows):,} files")


if __name__ == "__main__":
    main()
