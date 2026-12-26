#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache=${BLOOD_RUBY_CACHE:-"$HOME/.cache/blood-ruby/runtimes"}
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
version=$(ruby -Imotion/lib -rblood_motion/version -e 'print BloodMotion::VERSION')
export SOURCE_DATE_EPOCH=1798243200
mkdir -p pkg
file="blood-motion-$version.gem"
(cd motion && gem build blood-motion.gemspec --output "../pkg/$file")
ruby -rrubygems/package -e 'Gem::Package.new(ARGV.fetch(0)).verify' "pkg/$file"
