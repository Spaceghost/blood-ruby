#!/usr/bin/env python3
"""Run literal CRuby bootstrap assertions in separate interpreter processes."""

import argparse
import base64
from collections import Counter
import hashlib
import json
from pathlib import Path
import resource
import subprocess
import tempfile

from runtimes import CACHE, ROOT, RUNTIMES, binary, environment, version


def cases(source):
    lines = subprocess.check_output(
        [binary("cruby"), ROOT / "tools/bootstrap_cases.rb", source], env=environment()
    )
    for line in lines.splitlines():
        data = json.loads(line)
        code = base64.b64decode(data["source"])
        expected = base64.b64decode(data["expected"])
        yield data["suite"], data["line"], code, expected


def run_one(exe, env, directory, expected, timeout):
    with tempfile.TemporaryFile() as output, tempfile.TemporaryFile() as errors:
        try:
            result = subprocess.run(
                [exe, "test.rb"], stdin=subprocess.DEVNULL, stdout=output, stderr=errors,
                timeout=timeout, cwd=directory, env=env,
            )
        except subprocess.TimeoutExpired:
            return "timeout", "", None
        output.seek(0)
        errors.seek(0)
        actual = output.read(len(expected) + 128)
        diagnostic = errors.read(1024).decode("utf-8", errors="replace")
        if result.returncode < 0:
            return "signal", str(-result.returncode), None
        if actual != expected:
            if result.returncode:
                return "error", diagnostic.strip()[:240], result.returncode
            return "mismatch", f"{actual[:100]!r} != {expected[:100]!r}", result.returncode
        return "pass", diagnostic.strip()[:240], result.returncode


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=CACHE / "ruby-4.1.0")
    parser.add_argument("--runtime", action="append", choices=RUNTIMES)
    parser.add_argument("--suite", action="append")
    parser.add_argument("--require-pass", action="append", choices=RUNTIMES, default=[],
                        help="Exit nonzero if this runtime misses any selected case. Repeat for multiple runtimes.")
    parser.add_argument("--timeout", type=float, default=3.0)
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if not (args.source / "bootstraptest").is_dir():
        parser.error("a CRuby source tree with bootstraptest/ is required")
    names = args.runtime or list(RUNTIMES)
    if not set(args.require_pass) <= set(names):
        parser.error("--require-pass needs a selected runtime")
    executables = {name: binary(name) for name in names}
    programs = list(cases(args.source))
    missing = set(args.suite or []) - {p[0] for p in programs}
    if missing:
        parser.error(f"unknown or empty suites: {sorted(missing)}")
    env = environment()
    results = {"versions": {k: version(v) for k, v in executables.items()},
               "executables_sha256": {k: hashlib.sha256(Path(v).read_bytes()).hexdigest()
                                      for k, v in executables.items()},
               "timeout_seconds": args.timeout, "suites": {}}

    def check(exe, code, expected):
        with tempfile.TemporaryDirectory(prefix="blood-ruby-case-") as temp:
            script = Path(temp) / "test.rb"
            script.write_bytes(b"print(begin; " + code + b"\nend)\n")
            return run_one(exe, env, temp, expected, args.timeout)

    # Leave no cores or runaway logs from a runtime that fails a test.
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    resource.setrlimit(resource.RLIMIT_FSIZE, (8 * 1024 * 1024, 8 * 1024 * 1024))
    totals = {key: Counter() for key in names}
    print(f"{'Suite':12} {'cases':>5}" + "".join(f"{k:>12}" for k in names), flush=True)
    for suite in dict.fromkeys(p[0] for p in programs):
        if args.suite and suite not in args.suite:
            continue
        selected = [p for p in programs if p[0] == suite]
        rows = {}
        counts = Counter()
        for _, line, code, expected in selected:
            row = {}
            observed = {key: check(exe, code, expected) for key, exe in executables.items()}
            # An at_exit hook can produce the expected bytes on a deliberate
            # nonzero exit. Check against CRuby before accepting such results.
            if "cruby" not in observed and any(s == "pass" and rc for s, _, rc in observed.values()):
                observed["cruby"] = check(binary("cruby"), code, expected)
            reference = observed.get("cruby", ("pass", "", 0))
            if reference[0] != "pass":
                raise SystemExit(f"CRuby failed the reference check at {suite}:{line}: {reference}")
            for key in names:
                status, detail, rc = observed[key]
                if status == "pass" and rc != reference[2]:
                    status = "error"
                    detail = f"exited with {rc}, expected {reference[2]}: {detail}"
                row[key] = status
                totals[key][status] += 1
                counts[key] += status == "pass"
                if args.verbose and status != "pass":
                    print(f"{key} {suite}:{line} {status} {detail}", flush=True)
            if any(s != "pass" for s in row.values()):
                rows[str(line)] = {k: v for k, v in row.items() if v != "pass"}
        results["suites"][suite] = {"cases": len(selected), "passed": counts, "failures": rows}
        print(f"{suite:12} {len(selected):5}" + "".join(f"{counts[k]:12}" for k in names), flush=True)
    results["totals"] = totals
    print(json.dumps(totals, indent=2))
    if args.output:
        args.output.parent.mkdir(exist_ok=True, parents=True)
        args.output.write_text(json.dumps(results, indent=2) + "\n")
    expected = sum(row["cases"] for row in results["suites"].values())
    missed = [key for key in args.require_pass if not expected or totals[key]["pass"] != expected]
    if missed:
        raise SystemExit(f"Bootstrap checks failed on {', '.join(missed)}. Use --verbose for individual differences.")


if __name__ == "__main__":
    main()
