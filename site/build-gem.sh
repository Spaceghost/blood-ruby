#!/usr/bin/env bash
# Generate both index formats with RubyGems' own indexer. The root of
# this directory is also the gem source URL, including its trailing slash.
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${BLOOD_RUBY_CACHE:-$HOME/.cache/blood-ruby/runtimes}"
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
make gem
file=bloodshot-0.1.0.gem
ruby -rrubygems/package -e 'Gem::Package.new(ARGV.fetch(0)).verify' "pkg/$file"
dir=site/dist
mkdir -p "$dir/files" "$dir/gems"
cp "pkg/$file" "$dir/files/"
cp "pkg/$file" "$dir/gems/"
gem generate_index --compact --directory "$dir"
# Include only the preview binaries, gem, and published film if present.
(cd "$dir/files" && find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\n' | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
