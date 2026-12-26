#!/usr/bin/env python3
"""Project one published RubySpec report into file-order matching counts.

    python3 site/spec-baseline.py < results/rubyspec-v0.7.0.json > site/public/spec-base.json

Use null for unfinished files. A completed file with no matches has a real zero.
The digest covers the exact order as well as the names.
"""

import hashlib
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


if __name__ == "__main__":
    print(json.dumps(snapshot(sys.stdin.buffer.read()), separators=(",", ":")))
