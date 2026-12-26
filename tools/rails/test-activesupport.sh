#!/usr/bin/env bash
# Run the same four upstream test files with Rails alone and with the
# locally installed adapter. No Rails sources are patched or vendored.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cache=${BR_RAILS_HOME:-"$HOME/.cache/blood-ruby"}/rails-upstream
mkdir -p "$cache"
cache=$(realpath "$cache")
work=$(mktemp -d "${TMPDIR:-/tmp}/blood-rails.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export RAILS_ENV=test PARALLEL_WORKERS=1
unset RUBYOPT RUBYLIB BUNDLE_GEMFILE
version=$(ruby -rrubygems -e 'print Gem::Specification.load(ARGV.fetch(0)).version' "$root/blood-ruby-activesupport.gemspec")

check_version() (
    local rails=$1 rev=$2 checksum=$3 tree=rails-$2
    local archive=$cache/v$rails.tar.gz destination=$work/v$rails
    if [[ ! -f "$archive" ]]; then
        curl -fsSL --proto '=https' --retry 3 "https://codeload.github.com/rails/rails/tar.gz/$rev" -o "$archive.part"
        echo "$checksum  $archive.part" | sha256sum --check --quiet -
        mv "$archive.part" "$archive"
    fi
    echo "$checksum  $archive" | sha256sum --check --quiet -
    mkdir "$destination"
    tar --extract --gzip --file="$archive" --directory="$destination" --no-same-owner --strip-components=1 \
        "$tree/activesupport/test" "$tree/activesupport/MIT-LICENSE" \
        "$tree/tools/strict_warnings.rb" "$tree/tools/test_common.rb"
    cd "$destination"
    cat >Gemfile <<EOF
source "https://rubygems.org"
gem "activesupport", "$rails"
gem "blood-ruby-activesupport", "$version"
gem "minitest", "~> 5.0"
gem "logger"
gem "bigdecimal"
gem "base64"
EOF
    export BUNDLE_GEMFILE="$destination/Gemfile"
    bundle lock --local >lock.log 2>&1 || { cat lock.log; exit 1; }
    cd activesupport
    for mode in stock adapter; do
        extra=()
        if [[ "$mode" == adapter ]]; then extra=(-rblood-ruby-activesupport); fi
        log="$destination/$mode.log"
        ruby -Itest -rabstract_unit "${extra[@]}" -e '
          if defined?(BloodRuby::ActiveSupport)
            BloodRuby::ActiveSupport.install!(*BloodRuby::ActiveSupport::METHODS)
          end
          require "inflector_test"
          require "core_ext/string_ext_test"
          require "core_ext/object/blank_test"
          require "core_ext/erb_util_test"
        ' -- --seed 42 >"$log" 2>&1 || { cat "$log"; exit 1; }
        grep -E '^[1-9][0-9]* runs, [1-9][0-9]* assertions, 0 failures, 0 errors, 0 skips' "$log" >"$destination/$mode.result" ||
            { tail -16 "$log"; exit 1; }
        printf '%s %s  ' "$rails" "$mode"
        cat "$destination/$mode.result"
    done
    cmp "$destination/stock.result" "$destination/adapter.result"
)

check_version 7.2.4 48e05e6355f9c617758df1ee4f8c3f555d0f3d74 47bd784c97da2f2f4f42b422d9ec89e73cd36497a5c22cead87d7d446c6c803e
check_version 8.0.5.2 235c597b100321b6bd2d62f8df63707f42b25b2d 490a4c8b6ca80c635280fa23627008b3cdffc91540cafc1789e656e2c41e4359
check_version 8.1.4.1 3f290b759c8e2ffe7c257951b1255740751355e4 d54ef9f3cf32ec7a8ce78ff047822da155db96c096a06ce2967f62332d09a9dd
