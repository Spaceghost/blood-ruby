#!/usr/bin/env bash
# Compile the examples from an isolated gem installation with each VM.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^  VERSION = "\(.*\)"$/\1/p' gem/lib/bloodshot/version.rb)
./tools/build-gem.sh
cache="${BLOOD_RUBY_CACHE:-$HOME/.cache/blood-ruby/runtimes}"
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
export GEM_HOME="$PWD/pkg/gems" GEM_PATH="$PWD/pkg/gems"
mkdir -p "$GEM_HOME" pkg/test
gem install --local --no-document --force pkg/bloodshot-$version.gem
for script in gem/test/compile.rb gem/examples/contact.rb; do
    file="pkg/test/$(basename "$script" .rb)"
    ruby "$script" > "$file.ruby.blood.txt"
    bin/blood-ruby "$script" > "$file.blood.txt"
    cmp "$file.ruby.blood.txt" "$file.blood.txt"
    echo "identical Blood source for $script"
done
"$GEM_HOME/bin/bloodshot-rb" --demo > pkg/test/installed.blood.txt
cmp pkg/test/contact.blood.txt pkg/test/installed.blood.txt
bin/blood-ruby "$GEM_HOME/gems/bloodshot-$version/exe/bloodshot-rb" --demo > pkg/test/native.blood.txt
cmp pkg/test/contact.blood.txt pkg/test/native.blood.txt
"$GEM_HOME/bin/bloodshot-rb" --version
