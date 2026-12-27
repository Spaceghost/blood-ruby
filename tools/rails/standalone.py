#!/usr/bin/env python3
"""Verify that both interpreters ran the same selected upstream tests."""

import argparse
from collections import Counter
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import tarfile
from hashlib import sha256

from report import RESULTS, ROOT, digest, tests, verify


# Keep the inventory separate from the runner so dropping a file from both
# invocations cannot silently shorten the compatibility check.
SUITES = {
    "AccountControllerTest": "test/functional/account_controller_test.rb",
    "IssuesControllerTest": "test/functional/issues_controller_test.rb",
    "ProjectsControllerTest": "test/functional/projects_controller_test.rb",
    "IssueTest": "test/unit/issue_test.rb",
    "ProjectTest": "test/unit/project_test.rb",
    "Redmine::PaginationTest": "test/unit/lib/redmine/pagination_test.rb",
}
RUNTIMES = {"cruby": "ruby 3.4.", "blood-ruby": "blood-ruby "}
LIBS = ("prism", "bcrypt", "commonmarker", "nokogiri")


def inventory(log):
    summary = tests(log)
    text = log.read_text()
    verify(text.count("Run options: --seed 42 --verbose\n") == 1, f"Different test options in {log}")
    names = re.findall(r"^(\S+#\S+) = ", text, re.M)
    verify(len(set(names)) == len(names), f"Repeated test in {log}")
    # A warning can separate a test name from its status. Match the nth
    # test to the nth status, including the cases marked as skipped.
    outcomes = re.findall(r"\b\d+(?:\.\d+)? s = (\S+)$", text, re.M)
    verify(len(outcomes) == len(names) and set(outcomes) <= {".", "S"},
           f"Unexpected test result in {log}")
    verify(sorted(n for n, s in zip(names, outcomes) if s == "S") == summary["skipped"],
           f"Mismatched skip details in {log}")
    verify(summary["assertions"] > 0, f"Missing assertions in {log}")
    counts = Counter(name.partition("#")[0] for name in names)
    verify(counts.keys() == SUITES.keys(), f"Different test classes in {log}")
    return summary, {k: dict(file=v, tests=counts[k]) for k, v in SUITES.items()}


def manifest(archive, snapshot):
    inputs = {
        "/opt/redmine.tar.gz": digest(archive),
        "db/blood_ruby.sqlite3": digest(snapshot),
        "Gemfile.lock": digest(ROOT / "tools/rails/Redmine.lock"),
        "/work/rails/container.sh": digest(ROOT / "tools/rails/container.sh"),
        "/blood-ruby/blood-ruby": digest(ROOT / "bin/blood-ruby"),
    }
    for lib in LIBS:
        name = f"libblood_ruby_{lib}.so"
        inputs["/blood-ruby/" + name] = digest(ROOT / "bin" / name)
    with tarfile.open(archive, "r:gz") as tar:
        for path in SUITES.values():
            with tar.extractfile("redmine-6.1.7/" + path) as handle:
                inputs[path] = sha256(handle.read()).hexdigest()
    return inputs


def collect(out, image, archive, snapshot):
    expected = manifest(archive, snapshot)
    results = {}
    versions = {}
    for engine, prefix in RUNTIMES.items():
        stem = out / f"vm-tests-{engine}"
        records = stem.with_suffix(".sha256").read_text().splitlines()
        verify(sorted(records) == sorted(f"{value}  {key}" for key, value in expected.items()),
               f"Changed {engine} build, sources or initial database")
        version = stem.with_suffix(".version").read_text().strip()
        verify(version.startswith(prefix) and "\n" not in version, f"Unexpected {engine} executable")
        versions[engine] = version
        results[engine], groups = inventory(stem.with_suffix(".log"))
    verify(results["blood-ruby"] == results["cruby"],
           "Blood Ruby and CRuby ran different tests, assertions or skips")
    verify(results["cruby"]["tests"] == 1051 and results["cruby"]["assertions"] == 4167
           and len(results["cruby"]["skipped"]) == 3, "Changed Redmine 6.1.7 reference suite")
    return dict(
        generated_at=datetime.now(timezone.utc).isoformat(),
        application="Redmine 6.1.7", image=image, versions=versions,
        database="SQLite", network=False, seed=42,
        bundle_without=["development", "test", "minimagick"], test_helper="mocha 4.0.0",
        native_adapters=list(LIBS), components=[], inputs_sha256=expected,
        suites=groups, results=results,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--image", required=True)
    parser.add_argument("--snapshot", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True)
    args = parser.parse_args()
    data = collect(args.out, args.image, args.source, args.snapshot)
    path = RESULTS / "redmine-vm.json"
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    summary = data["results"]["blood-ruby"]
    print(f"Matched CRuby on {summary['tests']:,} tests, {summary['assertions']:,} assertions "
          f"and {len(summary['skipped'])} skips. Wrote {path.relative_to(ROOT)}.")
