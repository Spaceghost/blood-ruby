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
# Keep previously published pins installable from a clean build. The first
# preview had no GitHub release, so fetch from the live index by digest.
mkdir -p pkg/gem-history
while read -r digest file; do
    path="$dir/gems/$file"
    if [[ ! -f "$path" ]]; then
        cache="pkg/gem-history/$file"
        if [[ ! -f "$cache" ]]; then
            case "$file" in
                blood-ruby-*-0.10.0*.gem)
                    base="https://github.com/Spaceghost/blood-ruby/releases/download/components-v0.10.0"
                    ;;
                *) base="https://spacegho.st/blood-ruby/gems" ;;
            esac
            curl -fsSL --retry 3 --proto '=https' "$base/$file" -o "$cache.part"
            echo "$digest  $cache.part" | sha256sum --check --quiet -
            mv "$cache.part" "$cache"
        fi
        cp "$cache" "$path"
    fi
    echo "$digest  $path" | sha256sum --check --quiet -
    cp "$path" "$dir/files/"
done < site/gem-history.sha256
gem generate_index --compact --directory "$dir"
# Cover every downloadable archive, component gem and film present in this build.
(cd "$dir/files" && find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\n' | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
