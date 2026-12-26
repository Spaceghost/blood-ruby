#!/usr/bin/env bash
# Recreate the comparison builds without changing the system Ruby or Zig.
set -euo pipefail
root=${BLOOD_RUBY_CACHE:-"$HOME/.cache/blood-ruby/runtimes"}
jobs=${JOBS:-3}
revision=$(<"$(dirname "$0")/zruby-revision")
[[ $revision =~ ^[0-9a-f]{40}$ ]] || { echo 'Invalid ZRuby revision' >&2; exit 1; }
[[ $(uname -sm) == "Linux x86_64" ]] || { echo 'These pins target Linux x86-64' >&2; exit 1; }
mkdir -p "$root"
cd "$root"
root=$PWD
export PATH="$root/ruby/bin:$root/zig-ci:$PATH"
unset RUBYOPT RUBYLIB RUBY_YJIT_ENABLE RUBY_ZJIT_ENABLE

download_checked() {
    local path=$1 sha=$2 url=$3
    if [[ ! -f "$path" ]]; then
        curl --fail --location --retry 3 --output "$path.partial" "$url"
        printf '%s  %s\n' "$sha" "$path.partial" | sha256sum --check -
        mv "$path.partial" "$path"
    fi
    printf '%s  %s\n' "$sha" "$path" | sha256sum --check -
}

download_checked ruby-4.1.0.tar.xz \
    8376efd7f7bc01d7ab3af91da06f84eac2116092a06f1d01123eef4c0aba0236 \
    https://cache.ruby-lang.org/pub/ruby/4.1/ruby-4.1.0.tar.xz
if [[ ! -d ruby-4.1.0/bootstraptest ]]; then
    tar -xf ruby-4.1.0.tar.xz
fi
if [[ ! -x ruby/bin/ruby ]]; then
    (
        cd ruby-4.1.0
        CC=gcc ./configure --prefix="$root/ruby" --disable-install-doc --disable-yjit --disable-zjit
        make -j"$jobs"
        make install
    )
fi
# On a minimal Fedora system with the libyaml 0.2.5 runtime only, supply
# the matching header and linker name locally for the Psych extension.
if ! ruby -ryaml -e '' 2>/dev/null && [[ -e /usr/lib64/libyaml-0.so.2 ]]; then
    mkdir -p yaml/{include,lib}
    download_checked yaml/include/yaml.h \
        de39c9fc2b2c8584775e6d0dc0f13c8e778ceba47d419cff9d85465ca35d6954 \
        https://raw.githubusercontent.com/yaml/libyaml/0.2.5/include/yaml.h
    if [[ ! -e yaml/lib/libyaml.so ]]; then
        ln -s /usr/lib64/libyaml-0.so.2 yaml/lib/libyaml.so
    fi
    (cd ruby-4.1.0/ext/psych && ruby extconf.rb --with-libyaml-dir="$root/yaml" &&
        make -j"$jobs" && make install)
fi
ruby -rprism -rbase64 -rjson -ryaml -e 'abort RUBY_VERSION unless RUBY_VERSION == "4.1.0"'
ruby --version

download_checked mruby-4.1.1.tar.xz \
    09f97caba4b7c785491fdffaa3fa8984b89b13f098d685cd78026e4bbba74089 \
    https://github.com/mruby/mruby/releases/download/4.1.1/mruby-4.1.1.tar.xz
if [[ ! -x mruby-4.1.1/bin/mruby ]]; then
    tar -xf mruby-4.1.1.tar.xz
    (cd mruby-4.1.1 && CC=gcc LD=gcc ruby minirake -j"$jobs")
fi
mruby-4.1.1/bin/mruby --version

download_checked zig-ci.tar.xz \
    05e6f900c88475a55278cbea1bd8c561109845a7a1e506b9657796374024df30 \
    https://ziglang.org/builds/zig-x86_64-linux-0.18.0-dev.1813+f034c7617.tar.xz
if [[ ! -x zig-ci/zig ]]; then
    mkdir -p zig-ci
    tar -xf zig-ci.tar.xz --strip-components=1 -C zig-ci
fi
[[ $(zig version) == '0.18.0-dev.1813+f034c7617' ]] || { echo 'Wrong Zig version' >&2; exit 1; }
# Isolate each main revision, including its Zig cache and pinned submodules.
work="zruby-$revision"
if [[ ! -d "$work/.git" ]]; then
    git init -q "$work"
    git -C "$work" remote add origin https://github.com/tenderlove/zruby.git
fi
cd "$work"
if ! git rev-parse --verify --quiet HEAD >/dev/null; then
    git fetch --depth 1 origin "$revision"
    git checkout -q --detach "$revision"
fi
[[ $(git rev-parse HEAD) == "$revision" ]] ||
    { echo "Unexpected ZRuby revision in $PWD" >&2; exit 1; }
if [[ ! -x zig-out/bin/zruby ]]; then
    git submodule update --init --depth 1 prism rbs test/cruby
    zig build --fetch
    zig build -j"$jobs" -Doptimize=ReleaseFast
fi
zig-out/bin/zruby --version
