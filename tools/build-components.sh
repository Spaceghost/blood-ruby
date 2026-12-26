#!/usr/bin/env bash
# Build source gems, an archive for tests, or the complete Linux release.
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
case ${1:-} in
    --archive) ruby ext/blood_ruby_inflector/build.rb pkg/components ;;
    --platforms)
        BLOOD_CPU=generic ruby ext/blood_ruby_inflector/build.rb pkg/components
        ruby tools/package-components.rb
        ;;
    "") ;;
    *) echo "usage: $0 [--archive|--platforms]" >&2; exit 2 ;;
esac
