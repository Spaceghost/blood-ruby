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
sources=(Makefile README.md site/public/twitter.jpg package.blood package.lock notices src/*.blood tests/*.blood
         bench/*.rb bench/expected.json results/*.json results/README.md tools/*.sh tools/*.py tools/*.rb)
tar "${opts[@]}" --transform='s,^,blood-ruby/,' -cf - "${sources[@]}" | gzip -n > "$dir/files/blood-ruby-src.tar.gz"
(cd "$dir/files" && sha256sum -- *.tar.gz > SHA256SUMS)
