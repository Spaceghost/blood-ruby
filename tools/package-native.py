#!/usr/bin/env python3
"""Package the exact Linux VM and optional adapters checked against Redmine."""

import argparse
import gzip
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
import tarfile
import tomllib

ROOT = Path(__file__).resolve().parents[1]
LIBRARIES = ("prism", "bcrypt", "nokogiri", "commonmarker")
SOURCES = {"prism": "prism-2.3.0.gem", "bcrypt": "bcrypt-3.1.22.gem", "nokogiri": "libxml2-2.15.4.tar.xz"}
CREDITS = re.compile(r"^(?:COPYING|LICENSE|LICENCE|NOTICE|AUTHORS|COPYRIGHT)(?:$|[.-])", re.I)


def checked(path, checksum):
    data = path.read_bytes()
    if sha256(data).hexdigest() != checksum:
        raise ValueError(f"Wrong checksum for {path}")
    return data


def upstream(archives):
    recipe = (ROOT / "tools/build-adapter").read_text()
    for name, filename in SOURCES.items():
        match = re.search(rf"^  {name}\)\s+version=([\d.]+)\s+sha=([0-9a-f]{{64}})$", recipe, re.M)
        if not match or match[1] not in filename:
            raise ValueError(f"Check adapter build recipe for {name}")
        raw = checked(archives / filename, match[2])
        if filename.endswith(".gem"):
            with tarfile.open(fileobj=BytesIO(raw)) as gem:
                raw = gem.extractfile("data.tar.gz").read()
        with tarfile.open(fileobj=BytesIO(raw)) as source:
            if name == "nokogiri":
                base = filename.removesuffix(".tar.xz")
                yield f"{base}/Copyright", source.extractfile(f"{base}/Copyright").read()
                for member in source:
                    if member.isfile() and member.name.endswith((".c", ".h")):
                        blob = source.extractfile(member).read()
                        for i, block in enumerate(re.findall(rb"/\*.*?\*/", blob, re.S)):
                            if re.search(rb"copyright|permission to (?:use|copy)", block, re.I):
                                yield f"{member.name}.{i}.txt", block + b"\n"
            else:
                file = "LICENSE.md" if name == "prism" else "COPYING"
                yield f"{filename}/{file}", source.extractfile(file).read()


def rust_notices(cache, docs, metadata):
    yield "rust/COPYRIGHT-library.html", (docs / "COPYRIGHT-library.html").read_bytes()
    licenses = sorted((docs / "licenses").glob("*.txt"))
    if not {"MIT.txt", "Apache-2.0.txt"} <= {path.name for path in licenses}:
        raise ValueError("Missing Rust license texts")
    for path in licenses:
        yield f"rust/licenses/{path.name}", path.read_bytes()
    lock = ROOT / "ext/commonmarker/Cargo.lock"
    yield "Cargo.lock", lock.read_bytes()
    resolved = json.loads(metadata.read_bytes())
    active = {n["id"] for n in resolved["resolve"]["nodes"]}
    locked = {(p["name"], p["version"]): p for p in tomllib.loads(lock.read_text())["package"]}
    if active != {p["id"] for p in resolved["packages"]} or len(active) < 2:
        raise ValueError("Incomplete Cargo dependency data")
    for record in resolved["packages"]:
        name, version = record["name"], record["version"]
        entry = locked[name, version]
        if record["source"] != entry.get("source"):
            raise ValueError(f"Unexpected Cargo source for {name}")
        if "source" not in entry:
            continue
        crate = f"{name}-{version}"
        raw = checked(cache / (crate + ".crate"), entry["checksum"])
        found = False
        with tarfile.open(fileobj=BytesIO(raw)) as archive:
            for member in archive:
                if member.isfile() and CREDITS.match(Path(member.name).name):
                    yield "crates/" + member.name, archive.extractfile(member).read()
                    found = True
        if not found:
            raise ValueError(f"Missing notices for {crate}")


def package(args):
    page = json.loads((ROOT / "results/pages.json").read_bytes())
    tests = json.loads((ROOT / "results/redmine-vm.json").read_bytes())
    if tests["results"]["cruby"] != tests["results"]["blood-ruby"]:
        raise ValueError("Standalone Redmine tests did not match")
    entries = {"tools/with-adapters": (ROOT / "tools/with-adapters").read_bytes(),
               "README.md": (ROOT / "docs/linux.md").read_bytes()}
    for name in ["blood-ruby", *(f"libblood_ruby_{lib}.so" for lib in LIBRARIES)]:
        path = "bin/" + name
        checksum = page["sha256"][path]
        if tests["inputs_sha256"]["/blood-ruby/" + name] != checksum:
            raise ValueError(f"Redmine tests used a different {name}")
        entries[path] = checked(ROOT / path, checksum)
    for path in (ROOT / "notices").iterdir():
        if path.is_file():
            entries["notices/" + path.name] = path.read_bytes()
    for name, data in [*upstream(args.sources), *rust_notices(args.crates, args.rust_doc, args.metadata)]:
        key = "notices/native/" + name
        if Path(name).is_absolute() or ".." in Path(name).parts or key in entries or not data:
            raise ValueError(f"Invalid notice {name}")
        entries[key] = data
    entries["SHA256SUMS"] = "".join(f"{sha256(blob).hexdigest()}  {path}\n"
                                    for path, blob in sorted(entries.items())).encode()
    out = args.output
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("wb") as file, gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as stream:
        with tarfile.open(mode="w|", fileobj=stream) as archive:
            for path, blob in sorted(entries.items()):
                header = tarfile.TarInfo("blood-ruby/" + path)
                header.size = len(blob)
                header.mode = 0o755 if path.startswith(("bin/", "tools/")) else 0o644
                archive.addfile(header, BytesIO(blob))
    print(f"{sha256(out.read_bytes()).hexdigest()}  {out}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--sources", required=True, type=Path, help="Directory of upstream .gem and .tar.xz archives")
    cli.add_argument("--crates", required=True, type=Path, help="Cargo registry cache containing .crate files")
    cli.add_argument("--metadata", required=True, type=Path, help="Cargo metadata filtered to this Linux build")
    cli.add_argument("--rust-doc", required=True, type=Path, help="Rust sysroot share/doc/rust")
    cli.add_argument("--output", type=Path, default=ROOT / "pkg/blood-ruby-linux-x64-adapters.tar.gz")
    package(cli.parse_args())
