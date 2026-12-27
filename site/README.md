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
`make compare`, [the Redmine suite](../tools/rails/README.md) and
[both RubySpec export steps](../tools/rubyspec/README.md#publish-a-full-snapshot). Keep
the same native binary for the measurements and the download. Use
`site/build.sh --skip-compile` to package an already measured build.
`python3 site/check-build.py` verifies that the packaged Linux executable,
component gems, RubySpec harness and published samples have matching hashes.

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
can link directly to a workload, for example
[`titleize` on JRuby](https://spacegho.st/blood-ruby?engine=jruby&workload=titleize#activesupport).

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
layout. The benchmark film test checks the canvas and table against every median
in both JSON files. Run `WEBM=/tmp/bench.webm FULL=1 node site/test-live.mjs`
to capture a complete export. To check a local run, supply the full loopback URL
from `python3 tools/live.py --runs 7` including the `#live` suffix.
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

## ActiveSupport share page

The two URLs ending in `/activesupport` serve a static Open Graph card and
a captioned 16-second film. The homepage anchor `#activesupport` opens the
interactive results. The builder verifies both renders and stills against
`site/assay.sha256`. See [the rendering instructions](../film/assay/README.md)
for a new edition. Run `node site/test-assay.mjs https://spacegho.st` to
check both route prefixes, crawler previews, links and responsive playback.
