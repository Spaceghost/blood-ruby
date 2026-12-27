#!/usr/bin/env python3
"""Check the actual release tree before upload, including archived contents."""

from hashlib import sha256
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tarfile
from statistics import median

root = Path(__file__).resolve().parents[1]
dist = root / "site" / "dist"
files = dist / "files"


def check(ok, what):
    if not ok:
        raise SystemExit(f"Release mismatch in {what}")


def digest(data):
    return sha256(data).hexdigest()


def results(name):
    source = root / "results" / f"{name}.json"
    content = (dist / "results" / source.name).read_bytes()
    check(content == source.read_bytes(), source.name)
    return json.loads(content)


with tarfile.open(files / "blood-ruby-linux-x64.tar.gz") as archive:
    binary = archive.extractfile("blood-ruby").read()
check(binary == (root / "bin/blood-ruby").read_bytes(), "binary")
for name in ("single", "batch", "bootstrap"):
    check(results(name)["executables_sha256"]["blood-ruby"] == digest(binary), name)
spec = results("rubyspec")
subprocess.run([sys.executable, root / "tools/rubyspec/examples.py", "--check", dist / "results"], check=True)
check(spec["binary_sha256"] == digest(binary), "RubySpec interpreter")
check(set(spec["versions"]) == {"ruby", "blood-ruby"}, "RubySpec engines")
check(len(spec["files"]) == spec["summary"]["ruby"]["files"] == spec["summary"]["blood-ruby"]["files"], "RubySpec inventory")
check(sum(r["shared"] for r in spec["files"].values()) == spec["summary"]["shared"] > 0, "RubySpec shared passes")
baseline = json.loads((dist / "spec-base.json").read_bytes())
check(baseline["reference"] == spec["versions"]["ruby"] and baseline["sources"] == spec["sources"],
      "RubySpec baseline sources")
check(baseline["harness"] == spec["harness"], "RubySpec baseline harness")
previous = (root / "results" / f"rubyspec-v{baseline['version']}.json").read_bytes()
check(digest(previous) == baseline["report_sha256"], "RubySpec baseline digest")
old = json.loads(previous)
examples = json.loads((root / "results/rubyspec-examples.json").read_bytes())["files"]
history = baseline["changes"]
check(history["binary_sha256"] == digest(binary) and history["utc"] == spec["utc"] and
      history["current_sha256"] == digest((root / "results/rubyspec-examples.json").read_bytes()),
      "RubySpec changes belong to this run")
# Pinned rubyspec-examples.json from the previous GitHub release.
check(history["previous_sha256"] == "49da7b7f96dade4984dc0405190ac36df55f1b120f7986a9be1360a150d09b22",
      "RubySpec example baseline digest")
check(history["files"].keys() <= examples.keys(), "RubySpec changes inventory")
gained = lost = more = fewer = 0
for path, rows in examples.items():
    notes, missing = history["files"].get(path, [[], 0])
    before, after = (r["files"][path]["blood-ruby"] for r in (old, spec))
    indices = [note[0] for note in notes]
    check(indices == sorted(set(indices)) and all(0 <= i < len(rows) for i in indices) and
          0 <= missing <= before[1], f"RubySpec example positions in {path}")
    lost += missing
    passed = before[1] if before[0] == "complete" else 0
    for index, verdict, count in notes:
        current = rows[index][2]
        check(after[0] == "complete" and current and current[0] == "pass" and current[1] > 0 and
              verdict in ("pass", "fail", "error", "skip", "absent", "incomplete") and count >= 0 and
              (before[0] == "complete") == (verdict != "incomplete"), f"RubySpec changes in {path}")
        if verdict == "pass" and count:
            check(count != current[1], f"RubySpec unchanged assertions in {path}")
            more += count < current[1]
            fewer += count > current[1]
        else:
            gained += 1
            passed += 1
    check(passed - missing == (after[1] if after[0] == "complete" else 0), f"RubySpec net passes in {path}")
check([gained, lost, more, fewer] == [history[key] for key in (
      "new_passes", "lost_passes", "more_expectations", "fewer_expectations")], "RubySpec change totals")
paired = [results(name) for name in ("single", "batch")]
for data in paired:
    before = data["previous"]
    check(before["sha256"] == old["binary_sha256"] and
          before["version"].split()[1] == baseline["version"], "Comparison baseline")
    check(set(data["versions"]) == {"blood-ruby", "cruby", "mruby", "zruby"}, "Four Ruby engines")
    check(before["samples"].keys() == data["samples"].keys() == data["programs_sha256"].keys(),
          "Comparisons cover all programs")
    for key, values in data["samples"].items():
        source = (root / "bench" / f"{key}.rb").read_bytes()
        if data["repeat"] > 1:
            source = f"{data['repeat']}.times do\n".encode() + source + b"\nend\n"
        check(digest(source) == data["programs_sha256"][key], "Program bytes")
        check(values.keys() == data["versions"].keys(), "Runtime coverage")
        for sample in [*values.values(), before["samples"][key]]:
            for metric, runs in [("wall_ms", data["runs"]), ("cpu_ms", data["runs"]), ("peak_kib", data["rss_runs"])]:
                check(len(sample[metric]) == runs and all(x > 0 for x in sample[metric]),
                      f"{key} {metric} counts and values")
tag = "v" + paired[0]["versions"]["blood-ruby"].split()[1]
check(tag == "v" + spec["versions"]["blood-ruby"]["runtime"], "Release version")
index = (dist / "index.html").read_text()
for path in ("releases/tag/" + tag, f"tree/{tag}/results", f"tree/{tag}/tools",
             *(f"blob/{tag}/results/{name}.md" for name in ("rubyspec", "redmine", "components"))):
    check(f'https://github.com/Spaceghost/blood-ruby/{path}"' in index, f"Release link {path}")
check(f'/tree/{tag}/results"' in (dist / "live.html").read_text(), "Benchmark film report")
check(paired[0]["executables_sha256"] == paired[1]["executables_sha256"] == results("bootstrap")["executables_sha256"],
      "All engines use identical binaries for both runs and bootstrap")
append = results("append")
check(append["workload"] == "benchmark-append.rb" and
      append["sha256"] == digest((root / "tools" / append["workload"]).read_bytes()), "append workload")
check([run["sha256"] for run in append["engines"].values()] ==
      [old["binary_sha256"], spec["binary_sha256"]], "append interpreters")
for run in append["engines"].values():
    check(set(run["bytes"]) == {"5000", "10000", "20000"}, "append sizes")
    for point in run["bytes"].values():
        check(len(point["seconds"]) == append["runs"] == 5 and min(point["seconds"]) > 0 and
              round(median(point["seconds"]) * 1000, 4) == point["median_ms"], "append samples")
check(old["binary_sha256"] != spec["binary_sha256"] and old["harness"] == spec["harness"],
      "RubySpec rerun identity")
check([row["shared"] if row["blood-ruby"][0] == "complete" else None for row in old["files"].values()]
      == baseline["matches"], "RubySpec baseline file results")
check(len(baseline["matches"]) == len(spec["files"]) and baseline["files_sha256"] == spec["files_sha256"] ==
      digest("\n".join(spec["files"]).encode()), "RubySpec baseline file order")
for name, sha in spec["harness"].items():
    check(digest((root / "tools/rubyspec" / name).read_bytes()) == sha, f"RubySpec harness {name}")
rails = results("redmine")
check(rails["sha256"] == digest(binary), "Redmine interpreter")
rail_report = runpy.run_path(str(root / "tools/rails/report.py"))
check(rails["previous"]["sha256"] == old["binary_sha256"] and
      rails["previous"]["version"] == paired[0]["previous"]["version"], "Previous Rails binary")
for name in ("controller", "attributes", "replay"):
    # Recompute timings from the samples actually being published.
    check(rail_report[f"{'attribute' if name == 'attributes' else name}_summary"](rails["samples"][name]) ==
          rails["summary"][name], f"Rails {name} medians")
check(rail_report["direct_summary"]({"direct": rails["samples"]["direct"], "previous": rails["previous"],
                                    "binary_sha256": rails["sha256"]}) == rails["summary"]["direct"],
      "Direct VM comparisons")
request_summary = rail_report["request_summary"]
cycles = rails.get("request_cycles", [])
requests = rails["samples"]["requests"]
check(request_summary(requests, cycles=len(cycles) or 1) == rails["summary"]["requests"],
      "Redmine timing summaries")
if cycles:
    for name, extra in (("replay", "additional_replays"), ("attributes", "additional_attributes")):
        later = rails["samples"][extra]
        check(len(later) == len(cycles) - 1, f"Redmine {name} capture count")
        for measurement in later:
            rail_report["attribute_summary" if name == "attributes" else "replay_summary"](measurement)
size = len(rail_report["REQUEST_ORDER"])
for i, cycle in enumerate(cycles):
    rotation = {key: rows[i*size:(i+1)*size] for key, rows in requests.items()}
    times = {key: row["six_pages_ms"] for key, row in request_summary(rotation).items()}
    check(times == cycle["six_pages_ms"], f"Redmine rotation {i+1}")
check(rail_report["markdown"](rails) == (root / "results/redmine.md").read_text(), "Redmine report")
check(all(rails["load"][probe]["match"] for probe in ("active_support", "rails_stack", "inflector", "gzip", "concurrent_map", "rouge")),
      "ActiveSupport, Rails, inflector, gzip, concurrent map or Rouge probe")
deps = rails["parser"]["installed_gems"]
check(deps["blood_ruby"] == deps["ruby"] > 0, "Ruby syntax in installed gem libraries")
check((dist / "blood-ruby.wasm").read_bytes() == (root / "bin/blood-ruby.wasm").read_bytes(), "WASI")
old_adapters = results("adapters-v0.11.0")
check(digest((dist / "results/adapters-v0.11.0.json").read_bytes()) ==
      "b2e53d9de2f742650bd4027d0065eb68aa33d0c97b191cfdcb900bfbf77e5459", "0.11 adapter snapshot")
check(old_adapters["pages"]["routes"] == list(rails["summary"]["requests"]["stock"]["pages"]),
      "Redmine route list changed since 0.11")
components = results("components")
check(set(components) == {"ruby", "jruby", "truffleruby"}, "component engines")
gems = dict(rails["gems"])
component_report = runpy.run_path(str(root / "tools/compare-components.py"))
reference = components["ruby"]
for name, engine in components.items():
    check(name == engine["engine"] and engine["modes"] == ["stock", "adapter"], f"{name} component modes")
    check(component_report["summarize"](engine) == engine["summary"], f"{name} component samples")
    for field in ("active_support", "pairs", "rounds", "calls", "cpu"):
        check(reference[field] == engine[field], f"{name} component {field}")
    for operation, row in engine["summary"].items():
        for key in ("inputs_sha256", "outputs_sha256"):
            check(row[key] == reference["summary"][operation][key], f"{name} {operation} {key}")
    for name, checksum in engine["gems"].items():
        check(gems.setdefault(name, checksum) == checksum, name)
check(len(gems) == 4, "packaged components")
for line in (root / "site/gem-history.sha256").read_text().splitlines():
    expected, name = line.split()
    check(gems.setdefault(name, expected) == expected, name)
for gem, expected in gems.items():
    for path in (files / gem, dist / "gems" / gem):
        check(digest(path.read_bytes()) == expected, str(path))
movies = {}
for line in (root / "site/film.sha256").read_text().splitlines():
    movie_hash, movie = line.split()
    check(movie not in movies, "duplicate film")
    movies[movie] = movie_hash
    check(digest((files / movie).read_bytes()) == movie_hash, movie)
    size = (files / movie).stat().st_size
    check(size < 25 * 1024 * 1024, "movie size")
    check(f"'/files/{movie}':{size}" in (root / "site/worker.js").read_text(), "Worker movie size")
check(set(movies) == {path.name for path in files.glob("*.mp4")}, "film inventory")
check((dist / "film/announce.rb.txt").read_bytes() ==
      (root / "site/public/film/announce.rb.txt").read_bytes(), "film recipe")
public = root / "site/public"
for asset in public.rglob("*"):
    if asset.is_file():
        name = asset.relative_to(public)
        check((dist / name).read_bytes() == asset.read_bytes(), str(name))
listed = set()
for line in (files / "SHA256SUMS").read_text().splitlines():
    expected, name = line.split()
    check(digest((files / name).read_bytes()) == expected, name)
    listed.add(name)
check(listed == {path.name for path in files.iterdir() if path.name != "SHA256SUMS"}, "SHA256SUMS")
with tarfile.open(files / "blood-ruby-src.tar.gz") as source:
    expected_sources = [p.relative_to(root).as_posix()
                        for pattern in ("src/*.blood", "tests/*.blood", "lib/**/*.rb", "ext/blood_ruby_inflector/*.rb",
                                        "ext/blood_ruby_inflector/*.c", "ext/blood_ruby_inflector/*.blood.in",
                                        "tools/test-*.rb", "tools/test_*.py", "tools/rails/*.rb", "tools/rails/*.py", "results/*.md", "results/*.json")
                        for p in root.glob(pattern)]
    for path in (*expected_sources, "package.blood", "package.lock", "tools/portable-cc", "tools/rubyspec/run", "tools/rubyspec/compare", "tools/rubyspec/check-context", "tools/rubyspec/report.py", "tools/rubyspec/test_report.py", "tools/rubyspec/examples.py", "notices/RubySpec-LICENSE.txt",
                 "tools/rubyspec/README.md", *("tools/rubyspec/" + f for f in spec["harness"]), "tools/rails/redmine", "tools/rails/decimal.rb", "tools/rails/locales.rb", "tools/rails/test-activesupport.sh", "tools/rails/Redmine.lock",
                 "tools/benchmark-append.rb", "tools/compare-append.py", "docs/components.md",
                 "tools/compare-components.py", "motion/blood-motion.gemspec",
                 "motion/lib/blood_motion/scene.rb", "motion/test/test_motion.rb", "film/announce.rb",
                 "film/contact.flac", "film/plates.sh", "site/public/film/announce.rb.txt", "site/public/optics.js", "site/public/webm.js", "site/public/reel.js", "tools/live.py", *rails["gems"].keys()):
        if path.endswith(".gem"):
            path = path.rsplit("-", 1)[0] + ".gemspec"
        check(source.extractfile("blood-ruby/" + path).read() == (root / path).read_bytes(), path)
    for entry in source.getmembers():
        check((entry.isfile() or entry.isdir()) and not entry.name.startswith("/") and ".." not in Path(entry.name).parts, entry.name)
        check("/.env" not in entry.name and "/.git/" not in entry.name, entry.name)
print("Verified native and browser files, seven result sets, component gems, source archive and checksums")
