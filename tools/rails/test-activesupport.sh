#!/usr/bin/env bash
# Run the same ten upstream test files with Rails alone and with the
# locally installed adapter. No Rails sources are patched or vendored.
set -euo pipefail
case ${1:-} in
    "") compare=false ;;
    --compare) compare=true ;;
    *) echo "usage: $0 [--compare]" >&2; exit 2 ;;
esac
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
gem "builder"
gem "rexml"
EOF
    export BUNDLE_GEMFILE="$destination/Gemfile"
    bundle lock --local >lock.log 2>&1 || { cat lock.log; exit 1; }
    cd activesupport
    for mode in stock adapter; do
        extra=()
        if [[ "$mode" == adapter ]]; then extra=(-rblood-ruby-activesupport); fi
        log="$destination/$mode.log"
        rc=0
        ruby -Itest -rabstract_unit "${extra[@]}" -e '
          if defined?(BloodRuby::ActiveSupport)
            BloodRuby::ActiveSupport.install!(*BloodRuby::ActiveSupport::METHODS)
          end
          require "inflector_test"
          require "core_ext/string_ext_test"
          require "core_ext/object/blank_test"
          require "core_ext/erb_util_test"
          require "core_ext/hash_ext_test"
          require "core_ext/object/deep_dup_test"
          require "core_ext/object/to_query_test"
          require "hash_with_indifferent_access_test"
          require "multibyte_chars_test"
          require "multibyte_proxy_test"
        ' -- --seed 42 >"$log" 2>&1 || rc=$?
        summary=$(grep -E '^[1-9][0-9]* runs, [1-9][0-9]* assertions, [0-9]+ failures, [0-9]+ errors, [0-9]+ skips$' "$log") ||
            { tail -16 "$log"; exit 1; }
        printf '%s %s  %s\n' "$rails" "$mode" "$summary"
        if [[ $rc != 0 || "$summary" != *" 0 failures, 0 errors, 0 skips" ]]; then
            if [[ "$compare" != true || $rc -gt 1 ]]; then cat "$log"; exit 1; fi
            # Keep every failure message and backtrace. Only the prologue,
            # progress dots and elapsed time may differ between the runs.
            grep -Eq '^ +[0-9]+\) (Failure|Error|Skipped):' "$log" || { cat "$log"; exit 1; }
            grep -E '^[[:alnum:]_:]+Test#' "$log" || true
        fi
        {
            echo "$rc $summary"
            sed -nE '/^ +[0-9]+\) (Failure|Error|Skipped):/,$p' "$log"
        } >"$destination/$mode.result"
    done
    diff -u "$destination/stock.result" "$destination/adapter.result"
)

check_version 7.2.4 48e05e6355f9c617758df1ee4f8c3f555d0f3d74 47bd784c97da2f2f4f42b422d9ec89e73cd36497a5c22cead87d7d446c6c803e
check_version 8.0.5.2 235c597b100321b6bd2d62f8df63707f42b25b2d 490a4c8b6ca80c635280fa23627008b3cdffc91540cafc1789e656e2c41e4359
check_version 8.1.4.1 3f290b759c8e2ffe7c257951b1255740751355e4 d54ef9f3cf32ec7a8ce78ff047822da155db96c096a06ce2967f62332d09a9dd
