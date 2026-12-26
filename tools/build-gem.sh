#!/usr/bin/env bash
# Build using the upstream commit time for reproducible release archives.
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${BLOOD_RUBY_CACHE:-$HOME/.cache/blood-ruby/runtimes}"
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
pin=gem/lib/bloodshot/version.rb
version=$(sed -n 's/^  VERSION = "\(.*\)"$/\1/p' "$pin")
export SOURCE_DATE_EPOCH=$(sed -n 's/^  SOURCE_EPOCH = //p' "$pin")
mkdir -p pkg
(cd gem && gem build bloodshot.gemspec --output "../pkg/bloodshot-$version.gem")
ruby -rrubygems/package -e 'Gem::Package.new(ARGV.fetch(0)).verify' "pkg/bloodshot-$version.gem"
