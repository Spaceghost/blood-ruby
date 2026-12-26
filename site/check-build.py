#!/usr/bin/env python3
"""Check the actual release tree before upload, including archived contents."""

from hashlib import sha256
import json
from pathlib import Path
import tarfile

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
rails = results("redmine")
check(rails["sha256"] == digest(binary), "Redmine interpreter")
check((dist / "blood-ruby.wasm").read_bytes() == (root / "bin/blood-ruby.wasm").read_bytes(), "WASI")
for gem, expected in rails["gems"].items():
    for path in (files / gem, dist / "gems" / gem):
        check(digest(path.read_bytes()) == expected, str(path))
listed = set()
for line in (files / "SHA256SUMS").read_text().splitlines():
    expected, name = line.split()
    check(digest((files / name).read_bytes()) == expected, name)
    listed.add(name)
check(listed == {path.name for path in files.iterdir() if path.name != "SHA256SUMS"}, "SHA256SUMS")
with tarfile.open(files / "blood-ruby-src.tar.gz") as source:
    for path in ("tools/portable-cc", "tools/rails/redmine", "tools/rails/Redmine.lock",
                 "results/redmine.json", "docs/components.md", "motion/blood-motion.gemspec",
                 "motion/lib/blood_motion/scene.rb", "motion/test/test_motion.rb", *rails["gems"].keys()):
        if path.endswith(".gem"):
            path = path.rsplit("-", 1)[0] + ".gemspec"
        check(source.extractfile("blood-ruby/" + path).read() == (root / path).read_bytes(), path)
    for entry in source.getmembers():
        check((entry.isfile() or entry.isdir()) and not entry.name.startswith("/") and ".." not in Path(entry.name).parts, entry.name)
        check("/.env" not in entry.name and "/.git/" not in entry.name, entry.name)
print("Verified native and browser files, four result sets, component gems, source archive and checksums")
