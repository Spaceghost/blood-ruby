#!/usr/bin/env python3
"""Snapshot previous adapter effects, preserving the separate Rails controls."""
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys

tag = sys.argv[1]
root = Path(__file__).resolve().parents[1]
pin = subprocess.check_output(["git", "rev-parse", "--verify", f"{tag}^{{commit}}"], cwd=root, text=True).strip()
history = {"tag": tag, "commit": pin, "reports": {}, "components": {}}


def report(name):
    path = f"results/{name}.json"
    data = subprocess.check_output(["git", "show", f"{pin}:{path}"], cwd=root)
    history["reports"][path] = sha256(data).hexdigest()
    return json.loads(data)


for engine, data in report("components").items():
    results = {}
    for name, row in data["summary"].items():
        if row["enabled"]:
            results[name] = {k: row[k] for k in ("stock_ns", "adapter_ns", "inputs_sha256", "outputs_sha256")}
    history["components"][engine] = {
        "ruby": data["ruby"], "active_support": data["active_support"], "summary": results,
    }

redmine = report("redmine")
requests = redmine["summary"]["requests"]
history["pages"] = {
    "versions": {key: redmine["versions"][key] for key in ("redmine", "ruby", "rails", "sqlite")},
    "routes": list(requests["stock"]["pages"]),
    "six_pages_ms": {key: data["six_pages_ms"] for key, data in requests.items()},
}
print(json.dumps(history, indent=2))
