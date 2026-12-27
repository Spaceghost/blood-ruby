#!/usr/bin/env python3
"""Project one published RubySpec report into file-order matching counts.

    python3 site/spec-baseline.py --previous-examples previous.json < results/rubyspec-v0.12.0.json > site/public/spec-base.json

Use null for unfinished files. A completed file with no matches has a real zero.
The digest covers the exact order as well as the names.
"""

import argparse
import hashlib
from pathlib import Path
import json
import sys


def snapshot(raw):
    data = json.loads(raw)
    rows = data["files"]
    inventory = hashlib.sha256("\n".join(rows).encode()).hexdigest()
    if inventory != data["files_sha256"]:
        raise ValueError("File order does not match the inventory")
    status = data["file_columns"].index("status")
    shared = [r["shared"] if r["blood-ruby"][status] == "complete" else None for r in rows.values()]
    if (sum(x or 0 for x in shared) != data["summary"]["shared"] or
            shared.count(None) != data["summary"]["blood-ruby"]["incomplete"]):
        raise ValueError("Inconsistent file outcomes")
    return {
        "version": data["versions"]["blood-ruby"]["runtime"],
        "reference": data["versions"]["ruby"], "sources": data["sources"], "harness": data["harness"],
        "files_sha256": inventory, "report_sha256": hashlib.sha256(raw).hexdigest(),
        "matches": shared,
    }


def changes(old_report, new_report, old_files, new_files):
    """Summarize only passing examples in completed files, as in rubyspec/compare."""
    for key in ("sources", "harness", "image", "timeout", "files_sha256"):
        if old_report[key] != new_report[key]:
            raise ValueError(f"Different RubySpec {key}")
    if list(old_files) != list(new_files):
        raise ValueError("Incompatible example inventory")
    gained = lost = more = fewer = 0
    files = {}
    for path, rows in new_files.items():
        complete = new_report["files"][path]["blood-ruby"][0] == "complete"
        before = old_report["files"][path]["blood-ruby"][0] == "complete"
        prior = {(name, ordinal): cell for name, ordinal, cell, _ in old_files[path] if cell is not None}
        passes = {key for key, value in prior.items() if before and value[0] == "pass" and value[1] > 0}
        notes = []
        for i, (name, ordinal, cell, _) in enumerate(rows):
            if not complete or cell is None or cell[0] != "pass" or not cell[1]:
                continue
            key = (name, ordinal)
            previous = prior.get(key, ["absent", 0]) if before else ["incomplete", 0]
            if key not in passes:
                gained += 1
            else:
                passes.remove(key)
                if previous == cell:
                    continue
                if cell[1] > previous[1]:
                    more += 1
                else:
                    fewer += 1
            # Keep descriptions in the lazy-loaded shards. The index here
            # is bound to a digest of those exact, ordered example rows.
            notes.append([i, *previous])
        lost += len(passes)
        if notes or passes:
            files[path] = [notes, len(passes)]
    return dict(new_passes=gained, lost_passes=lost, more_expectations=more,
                fewer_expectations=fewer, files=files)


def add_examples(base, raw, previous, directory):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools/rubyspec"))
    from examples import validate
    old, new = json.loads(raw), json.loads((directory / "rubyspec.json").read_bytes())
    current = (directory / "rubyspec-examples.json").read_bytes()
    old_blob = previous.read_bytes()
    a, b = json.loads(old_blob), json.loads(current)
    for rows, summary, digest in ((a, old, base["report_sha256"]),
                                  (b, new, hashlib.sha256((directory / "rubyspec.json").read_bytes()).hexdigest())):
        if rows["report_sha256"] != digest or rows["binary_sha256"] != summary["binary_sha256"]:
            raise ValueError("Examples belong to a different run")
        validate(rows["files"], summary["files"])
    base["changes"] = changes(old, new, a["files"], b["files"])
    base["changes"].update(utc=new["utc"], binary_sha256=new["binary_sha256"],
                           previous_sha256=hashlib.sha256(old_blob).hexdigest(),
                           current_sha256=hashlib.sha256(current).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--previous-examples", type=Path, help="The previous release's rubyspec-examples.json")
    parser.add_argument("--results", type=Path, default=Path(__file__).resolve().parents[1] / "results")
    args = parser.parse_args()
    source = sys.stdin.buffer.read()
    baseline = snapshot(source)
    if args.previous_examples:
        add_examples(baseline, source, args.previous_examples, args.results)
    print(json.dumps(baseline, separators=(",", ":")))
