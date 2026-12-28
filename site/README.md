# The blood-ruby site

The same Cloudflare Worker serves both
[spacegho.st/blood-ruby](https://spacegho.st/blood-ruby) and
[spacegho.st/blood.rb](https://spacegho.st/blood.rb).
The canonical URL is `/blood-ruby`. The two route patterns are
`spacegho.st/blood-ruby*` and `spacegho.st/blood.rb*`. The trailing wildcards
also match links with query parameters. The Worker checks the path boundary
and passes other names through to the existing origin.

## Local preview and checks

Use Node 22 or newer. Build from the repository root with the Blood toolchain.
Use a recent RubyGems with `rubygems-generate_index` for the hosted gem index.
`./site/build-gem.sh` produces both the compact and classic formats.
It restores the pinned packages in `site/gem-history.sha256` on a clean
build. Keep this list up to date as releases ship so existing lockfiles
continue to work.
The site build assembles a static tree using the current source, the native CLI,
the WASI playground and the checked-in results. After VM changes rerun
[the paired runtime comparison](../README.md#compare-the-runtimes), [the Redmine suite](../tools/rails/README.md) and
[both RubySpec export steps](../tools/rubyspec/README.md#publish-a-full-snapshot). Keep
the same native binary for the measurements and the download. Use
`site/build.sh --skip-compile` to package an already measured build.
`python3 site/check-build.py` verifies that the packaged Linux executable,
component gems, RubySpec harness and published samples have matching hashes.

The [optional Linux archive](../docs/linux.md) is a separate GitHub
release asset. After `tools/build-adapter all`, run the standalone Redmine
`pages` and `vm-test` checks with the exact VM and shared libraries being
shipped. Use the [published previous binary](../tools/rails/README.md#reproduce-a-run)
for both the probe and the full page comparison. Run
`BR_PREVIOUS=/path/to/v0.13.0/blood-ruby BR_PUBLISH_PAGES=1 tools/rails/redmine pages`
followed by `tools/rails/redmine vm-test` to write both reports.
The packaging step needs Python 3.11 or newer, the locked Cargo registry
cache, the Rust toolchain notices, and copies of the three upstream archives
used by `tools/build-adapter`. From the repository root, with those archives
in `$sources`, run

```sh
mkdir -p pkg
cargo metadata --locked --manifest-path ext/commonmarker/Cargo.toml \
  --format-version 1 --filter-platform x86_64-unknown-linux-gnu > pkg/metadata.json
python3 tools/package-native.py --sources "$sources" --metadata pkg/metadata.json \
  --crates "${CARGO_HOME:-$HOME/.cargo}"/registry/cache/index.crates.io-* \
  --rust-doc "$(rustc --print sysroot)/share/doc/rust"
```

The script verifies the upstream archive and crate digests against the
adapter build recipe and Cargo lockfile. It rejects mismatches between installed binaries and the two
reports. Extract `pkg/blood-ruby-linux-x64-adapters.tar.gz` into a clean
directory and run the [installation check](../docs/linux.md). Verify the
complete release with `python3 site/check-build.py --native-archive pkg/blood-ruby-linux-x64-adapters.tar.gz`
before uploading. This compares the binaries inside the download to the ones
used for the full Redmine pages.

The build fills the release summary from the two RubySpec reports, the
paired CPU samples and the standalone page measurements. The numbers link
to their charts and appear in the initial HTML, even before scripts run.

Choose **Run in the playground** under a program in the four-engine chart,
or [open Mandelbrot](https://spacegho.st/blood-ruby?program=floats#play).
The build verifies every source file against the single-process measurement
and every expected result against `bench/expected.json`. The browser runs one
copy in WebAssembly and checks unchanged programs against that output.
The chart keeps the Linux measurements. Links to the original program
exclude local edits.

In the four-engine chart, **Wall time** includes process launch and time
waiting for the host. **CPU time** counts user and system time in the
Ruby process. The release comparison shows the same program and timer
for the previous and current binaries. Negative changes mean less time
or memory. The Redmine section compares complete page requests on both VMs,
including boot, first requests, steady-state wall and CPU time and peak memory.
Select **Active Record** to isolate a database query, **Rails JSON** to remove
the database or **CRuby + gem** for the optional ActiveSupport components.

The [RubySpec explorer](https://spacegho.st/blood-ruby#rubyspec) uses one
mark per source file. Filters update both engines and the shared example
count. Click a mark or use the arrow keys to inspect the pinned source.
Open **Compare examples** for detailed results. The browser fetches a group
of 128 files on demand. Both the build and the browser check that the
detailed records refer to the current run. The site also verifies the
shipped groups against the full example export.

For a new component release, build the Linux and Java gems with
`tools/build-components.sh --platforms`, install them in the target runtimes,
then [measure the installed files](../docs/components.md#measure-your-runtime).
A clean checkout downloads missing platform gems from the tagged release.
The site verifies every package against `results/components.json`. The chart
links to individual calls such as
[`titleize` on JRuby](https://spacegho.st/blood-ruby?engine=jruby&workload=titleize#activesupport).

The expandable comparisons below the ActiveSupport and **CRuby + gem** charts
use stock Rails from each release's own run. The old medians and input
and output checksums come from the tagged reports. Reproduce the snapshot
with `python3 site/adapter-history.py v0.13.0 | cmp - results/adapters-v0.13.0.json`.
The charts hide historical rows when the versions, routes or examples
no longer match.

The runtime and Redmine charts also provide links that preserve the displayed
measurement, program, timer and comparison. Open
[repeated Mandelbrot](https://spacegho.st/blood-ruby?metric=batch&program=floats#compare),
[array allocation CPU time](https://spacegho.st/blood-ruby?metric=batch&program=allocations&clock=cpu#compare),
[CPU time for six full pages across releases](https://spacegho.st/blood-ruby?rails=app&timer=cpu&against=previous#rails),
[nested keys on the two warmed VMs](https://spacegho.st/blood-ruby?rails=warm&against=previous&task=keys#rails) or
[the YAML-only page test](https://spacegho.st/blood-ruby?rails=pages&config=yaml#rails).

The announcement uses v0.10.0 measurements. Its [Ruby program](public/film/announce.rb.txt)
uses Blood Motion and Bloodshot. Use the matching results from the v0.10.0
tag to reproduce the titles. The [original film guide](../film/README.md)
describes the earlier v0.2.0 edit. The build verifies the current film, portrait
cut and original MP4 against `site/film.sha256`. It reuses cached copies in
`site/dist/files/` or `film/out/` or downloads each missing cut from its
GitHub release. With H.264 and AAC support in Chrome, run
`SLOW_DATA=1 node site/test-film.mjs` to check the fragment target, six
chapter jumps, all captions and the absence of an automatic video request.

```sh
site/build.sh
npm ci --prefix site
node site/preview.mjs
```

Visit [the local page](http://127.0.0.1:38851/blood-ruby/) or its
[alias](http://127.0.0.1:38851/blood.rb/). The preview uses the production
Worker for response headers and video byte ranges.
In another terminal, set `CHROME` to the installed browser's executable
and run `npm test --prefix site`. The test runs real programs through WASI,
checks errors and timeout handling, and exercises the charts and responsive
layout. The film’s **Inspect this frame** panel links to the exact program in
the playground. The benchmark film test checks the canvas and table against every median
in both JSON files, including CPU time, peak memory and release changes.
Use [the release comparison](https://spacegho.st/blood-ruby/live.html?compare=releases&metric=batch&program=floats)
to start on Mandelbrot. For a fresh run, pass the full loopback URL printed
by `python3 tools/live.py --runs 7` to `node site/test-live.mjs`, including
the `#live` suffix.

**Save WebM** renders 1,200 frames at 30 fps for all ten programs. On browsers
with [WebCodecs](https://www.w3.org/TR/webcodecs/) VP8 encoding, each frame
gets its own timestamp. Rendering can take longer than playback. Every
program starts a new [WebM cluster](https://www.webmproject.org/docs/container/)
with a keyframe and a seek point. **Stop and save** downloads the frames
already rendered. Where only real-time capture is available, **Record WebM**
records at up to 30 fps. Busy systems can drop frames in that mode. The
movie stays in the browser until download.

To save the two full CPU comparisons from the preview, run these from
the repository root. They use seven processes per interpreter and ten runs
per process. The test checks the timestamps, scene changes and labels sent
to the VP8 encoder against the measurements for all 1,200 frames.

```sh
WEBM=/tmp/engines.webm WEBM_COMPARE=engines FULL=1 node site/test-live.mjs
WEBM=/tmp/releases.webm WEBM_COMPARE=releases FULL=1 node site/test-live.mjs
```

`node site/test-webm.mjs` uses Chromium to encode,
decode and seek across three short scenes. Set `SAMPLE_WEBM` to keep
its test file.

A second pass exercises the interactive canvas renderer without WebGL2.
Set `SLOW_WORKER=1` to delay the first worker download beyond the execution
limit and verify that the budget starts with the interpreter. Font licenses
are in `public/fonts`.

With `CHROME` set, `npm run identity --prefix site` renders alternate digital posters,
the multi-resolution favicon and home screen icons from the shader, SVG
marks and typefaces. Alternate posters go into `film/out/studies/`. The public cards
are `public/twitter.jpg` and `public/opengraph.jpg`. Both use the captioned
print from `blood-ruby.png`, encoded as a full-color JPEG. After release, `node site/test-links.mjs` verifies both
paths with X and Open Graph user agents and checks each asset byte for byte.

## Release

The production script uses [Workers direct uploads](https://developers.cloudflare.com/workers/static-assets/direct-upload/).
The upload session covers files in `site/dist/` only. `site/worker.js` handles
both prefixes with the ASSETS binding. The deployment command updates
`blood-ruby-site` while leaving DNS, zone settings and routes alone.
Set `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` in the environment.
Keep credentials out of the tree. After local tests, run
`node site/deploy.mjs` and verify both public URLs with
`node site/test-browser.mjs https://spacegho.st/blood.rb` and
`node site/test-browser.mjs https://spacegho.st/blood-ruby`.
The browser checks exercise both animation renderers. They sample the tip
of the ruby immediately before and after the drop detaches, the next drop
forms and the 32-second cycle restarts.
