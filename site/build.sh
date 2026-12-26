#!/usr/bin/env bash
# Build the static tree from an allowlist. The release contains no build cache.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
if [[ ${1:-} != --skip-compile ]]; then make build wasm; fi
dir=site/dist
mkdir -p "$dir/files" "$dir/results"
cp results/{single,batch,bootstrap}.json "$dir/results/"
cp -a site/public/. "$dir/"
cp bin/blood-ruby.wasm "$dir/"
cp -a notices "$dir/"
opts=(--sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner)
tar "${opts[@]}" -cf - notices -C bin blood-ruby | gzip -n > "$dir/files/blood-ruby-linux-x64.tar.gz"
# Keep source tarballs lightweight while preserving the README cover.
src_metadata=$(mktemp -d)
trap 'rm -r "$src_metadata"' EXIT
sed 's|(site/public/blood-ruby.png)|(https://spacegho.st/blood-ruby/blood-ruby.png)|' README.md > "$src_metadata/README.md"
sources=(Makefile package.blood package.lock notices src/*.blood tests/*.blood
         bench/*.rb bench/expected.json results/*.json results/README.md tools/*.sh tools/*.py tools/*.rb tools/zruby-revision tools/release gem/RELEASE.md
         gem/*.gemspec gem/README.md gem/examples/*.rb gem/lib/*.rb gem/lib/bloodshot/*.rb gem/test/*.rb gem/exe/*)
tar "${opts[@]}" --transform='s,^,blood-ruby/,' -cf - "${sources[@]}" -C "$src_metadata" README.md | gzip -n > "$dir/files/blood-ruby-src.tar.gz"
./site/build-gem.sh
