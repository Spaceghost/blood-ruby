#!/usr/bin/env bash
# Build two source gems and, optionally, an archive for a second Ruby ABI
# on the same CPU and OS. The archive is never shipped inside a source gem.
set -euo pipefail
cd "$(dirname "$0")/.."
cache=${BLOOD_RUBY_CACHE:-"$HOME/.cache/blood-ruby/runtimes"}
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
mkdir -p pkg/components
export SOURCE_DATE_EPOCH=1798156800
for name in blood-ruby-inflector blood-ruby-activesupport; do
    version=$(ruby -rrubygems -e 'puts Gem::Specification.load(ARGV.fetch(0)).version' "$name.gemspec")
    gem build "$name.gemspec" --output "pkg/components/$name-$version.gem"
done
if [[ ${1:-} == --archive ]]; then
    ruby ext/blood_ruby_inflector/build.rb pkg/components
fi
