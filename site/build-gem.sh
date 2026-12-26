#!/usr/bin/env bash
# Generate both index formats with RubyGems' own indexer. The root of
# this directory is also the gem source URL, including its trailing slash.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^  VERSION = "\(.*\)"$/\1/p' gem/lib/bloodshot/version.rb)
cache="${BLOOD_RUBY_CACHE:-$HOME/.cache/blood-ruby/runtimes}"
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
./tools/build-gem.sh
./tools/build-motion.sh
motion=$(ruby -Imotion/lib -rblood_motion/version -e 'print BloodMotion::VERSION')
dir=site/dist
mkdir -p "$dir/files" "$dir/gems"
for file in "bloodshot-$version.gem" "blood-motion-$motion.gem"; do
    cp "pkg/$file" "$dir/files/"
    cp "pkg/$file" "$dir/gems/"
done
gem generate_index --compact --directory "$dir"
# Cover every downloadable archive, component gem and film present in this build.
(cd "$dir/files" && find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\n' | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
