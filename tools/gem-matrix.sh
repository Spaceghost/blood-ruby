#!/usr/bin/env bash
# Check the packaged gem with unmodified Ruby distributions. Run
# tools/test-gem.sh first. Each VM has a clean gem directory and no network.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^  VERSION = "\(.*\)"$/\1/p' gem/lib/bloodshot/version.rb)
for ruby in 3.1 3.4 4.0; do
    podman run --rm --security-opt=label=disable --network=none \
        -v "$PWD/pkg/bloodshot-$version.gem:/tmp/bloodshot.gem:ro" \
        -v "$PWD/pkg/test:/tmp/reference:ro" \
        -v "$PWD/gem/test:/tmp/checks:ro" \
        "docker.io/library/ruby:$ruby-bookworm" bash -ec '
            ruby --version
            gem install --local --no-document /tmp/bloodshot.gem
            bloodshot-rb --demo > /tmp/demo
            cmp /tmp/reference/contact.blood.txt /tmp/demo
            ruby /tmp/checks/compile.rb > /tmp/compile
            cmp /tmp/reference/compile.blood.txt /tmp/compile
            bloodshot-rb /tmp/checks/compile.rb > /tmp/cli
            cmp /tmp/compile /tmp/cli
            bloodshot-rb --version
        '
done
