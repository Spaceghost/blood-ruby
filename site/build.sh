#!/usr/bin/env bash
# Build the static tree from an allowlist. The release contains no build cache.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
if [[ ${1:-} != --skip-compile ]]; then make build wasm; fi
dir=site/dist
mkdir -p "$dir/files" "$dir/results"
cp results/{single,batch,bootstrap,redmine,redmine-vm,pages,components,issue-cards,adapters-v0.13.0,rubyspec,append}.json "$dir/results/"
python3 - "$dir/results/programs.json" <<'PY'
from pathlib import Path
import json, sys

expected = json.loads(Path("bench/expected.json").read_text())
programs = {name: {"source": Path(f"bench/{name}.rb").read_text(), "expected": output}
            for name, output in expected.items()}
Path(sys.argv[1]).write_text(json.dumps(programs, separators=(",", ":")) + "\n")
PY
python3 tools/rubyspec/examples.py --site "$dir/results"
cp -a site/public/. "$dir/"
python3 -B site/highlights.py
# Keep the archive available when a new announcement goes live. Each cut has
# an independent cache entry and a pinned release digest.
while read -r film_sha film; do
    dest="$dir/files/$film"
    [[ -f "$dest" && $(sha256sum "$dest" | cut -d' ' -f1) == "$film_sha" ]] && continue
    if [[ -f "film/out/$film" && $(sha256sum "film/out/$film" | cut -d' ' -f1) == "$film_sha" ]]; then
        cp "film/out/$film" "$dest"
    else
        version=${film#blood-ruby-}
        version=${version%-portrait.mp4}
        version=${version%.mp4}
        curl --fail --location --retry 3 --silent --show-error \
            "https://github.com/Spaceghost/blood-ruby/releases/download/blood-ruby-film-v$version/$film" \
            -o "$dest.part" </dev/null
        printf '%s  %s\n' "$film_sha" "$dest.part" | sha256sum --check --quiet
        mv "$dest.part" "$dest"
    fi
done < site/film.sha256
(cd "$dir/files" && sha256sum --check --quiet ../../film.sha256)
cp bin/blood-ruby.wasm "$dir/"
tools/build-components.sh
mkdir -p "$dir/gems"
# Use the exact platform binaries measured by the component benchmark.
# Run tools/build-components.sh --platforms to prepare a new release.
for name in blood-ruby-activesupport-0.14.0.gem blood-ruby-inflector-0.14.0{,-java,-x86_64-linux-gnu}.gem; do
    file="pkg/components/$name"
    if [[ ! -f "$file" ]]; then
        curl -fLsS --retry 3 "https://github.com/Spaceghost/blood-ruby/releases/download/v0.14.0/$name" -o "$file.part"
        mv "$file.part" "$file"
    fi
    python3 - "$file" <<'PY'
from hashlib import sha256
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
bench = json.loads(pathlib.Path("results/components.json").read_text())
expected = {row["gems"][path.name] for row in bench.values() if path.name in row["gems"]}
if expected != {sha256(path.read_bytes()).hexdigest()}:
    raise SystemExit(f"{path} does not match the benchmarked release")
PY
    cp "$file" "$dir/files/"
    cp "$file" "$dir/gems/"
done
cp -a notices "$dir/"
opts=(--sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner)
tar "${opts[@]}" -cf - notices -C bin blood-ruby | gzip -n > "$dir/files/blood-ruby-linux-x64.tar.gz"
# Keep source tarballs lightweight while preserving the README cover.
src_metadata=$(mktemp -d)
trap 'rm -r "$src_metadata"' EXIT
sed 's|(site/public/blood-ruby.png)|(https://spacegho.st/blood-ruby/blood-ruby.png)|' README.md > "$src_metadata/README.md"
sources=(Makefile package.blood package.lock notices src/*.blood src/*.c tests/*.blood
         bench/*.rb bench/expected.json results/*.json results/*.md tools/*.sh tools/*.py tools/*.rb tools/stdlib-gems.sha256 tools/zruby-revision tools/build-adapter tools/with-adapters tools/release tools/portable-cc
         tools/rubyspec/{run,compare,check-context,*.rb,*.py,README.md}
         tools/rails/{redmine,Redmine.lock,*.sh,*.rb,*.py,README.md} docs/*.md blood-ruby-*.gemspec lib/*.rb lib/blood_ruby/*.rb
         ext/blood_ruby_inflector/{*.rb,*.c,*.blood.in} gem/RELEASE.md
         ext/{prism,bcrypt,nokogiri}/adapter.c ext/bcrypt/compat/ruby/util.h
         ext/commonmarker/{Cargo.toml,Cargo.lock,src/lib.rs}
         film/{README.md,*.sh,*.rb,*.py,*.mjs,*.in,*.ffgraph,*.frag,*.glsl,*.c,clang,Containerfile,contact.flac}
         site/public/{film/announce.rb.txt,live.html,live.css,reel.js,webm.js,cut.js,optics.js,favicon.svg,mark.svg,fonts/*}
         motion/*.gemspec motion/README.md motion/examples/*.rb motion/lib/*.rb motion/lib/blood_motion/*.rb motion/test/*.rb motion/exe/*
         gem/*.gemspec gem/README.md gem/examples/*.rb gem/lib/*.rb gem/lib/bloodshot/*.rb gem/test/*.rb gem/exe/*)
tar "${opts[@]}" --transform='s,^,blood-ruby/,' -cf - "${sources[@]}" -C "$src_metadata" README.md | gzip -n > "$dir/files/blood-ruby-src.tar.gz"
./site/build-gem.sh
