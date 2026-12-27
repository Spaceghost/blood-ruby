# Test Blood Ruby against RubySpec

[Read the latest comparison](../../results/rubyspec.md) · [Inspect the file counts](../../results/rubyspec.json)

This harness runs the upstream [RubySpec suite](https://github.com/ruby/spec/tree/1f4ffec63aff64c3c1bf494a55e8b79b4d4063ea)
through [MSpec](https://github.com/ruby/mspec/tree/521207f313abfaffd56dca274475c56012f90221).
Both engines load the same unmodified files. The reference is CRuby 3.4.13 on
Linux because Blood Ruby currently targets Ruby 3.4. The separate [speed
comparison](../../results/README.md) uses a newer CRuby.

MSpec raises an error for unknown engines in its `fixnum_min` and
`fixnum_max` helpers. The runner supplies Blood Ruby's signed 64-bit limits
for these two helpers, with a control that checks the boundary on each engine.
Version and engine guards still see the actual runtime. When comparing saved
runs, rerun both binaries with the same harness revision.

## Start small

Use Linux x86-64, rootless Podman, curl and Python 3.12 or later. A host
Ruby installation is optional. From the repository root, build the native
interpreter and run the five-file smoke suite.

```sh
BLOOD_CC="$PWD/tools/portable-cc" make build
tools/rubyspec/run --quick --strict
```

The first run downloads the pinned Ruby image and two source archives.
The [launcher](run) verifies their identities and extracts fresh read-only
sources every time. Set `BR_SPEC_HOME` to change the default cache at
`~/.cache/blood-ruby/rubyspec`. Set `CONTAINER_ENGINE=docker` to select Docker.

```sh
# Reuse the local archives and image.
tools/rubyspec/run --offline language core/string
tools/rubyspec/run --offline --blood-only core/array/pack
tools/rubyspec/run --offline --binary bin/dev core/string/insert_spec.rb

# Run all 3,798 files and retain the individual examples.
tools/rubyspec/run --offline --out /tmp/blood-ruby-spec
python3 tools/rubyspec/test_report.py
```

With no paths, the launcher selects all `*_spec.rb` files under `language`,
`core`, `library` and `command_line`. This inventory excludes `optional`
and `security`. A partial run prints individual diagnostics for up to
twelve files. For a larger run, inspect `examples.jsonl` in the output
directory. The default is `$BR_SPEC_HOME/last`. Each line contains the engine,
relative spec path and result. For example, show the first failing examples
with jq.

```sh
jq -r 'select(.[0]=="blood-ruby") | .[1] as $path | .[2].examples[]? |
  select(.[1]=="error" or .[1]=="fail") | [$path, .[0], .[3]] | @tsv' \
  /tmp/blood-ruby-spec/examples.jsonl | head
```

## How to read the results

- The [MSpec reporter](runner.rb) records expectations, failures, exceptions
  and skips. A pass requires MSpec's pass event, a positive expectation count,
  and successful teardown and mock verification.
- Before either engine can contribute results, it must produce the expected
  outcomes and expectation counts for all 21 [control examples](control.rb).
  The controls include deliberate failures, an exception after a passing
  example, a missing mock call and version guards. They never count as specs.
- Run `tools/rubyspec/check-context --offline` after installing the pinned
  dependencies. This runs the same isolated reporter with three additional
  checks for shared setup and teardown. MSpec calls `initialize_copy` to
  discard cached hooks when it duplicates a shared context. Before 0.11
  Blood Ruby could reuse the first parent's hooks for a later group and
  inadvertently exercise the wrong arguments. The extra checks run separately
  so that the upstream suite and comparison metadata stay stable.
- Each file runs in a fresh child process with a fresh working directory and
  temporary home. The [supervisor](worker.rb) checks the exit status and event
  stream. Errors outside an example, incomplete reports, timeouts and signals
  count as incomplete files. Successfully recorded examples in a partial file
  remain visible. A complete file can have failures or no applicable examples.
- A **shared pass** requires a complete file on both engines, a passing example
  with the same description and occurrence within that file, and equal numbers
  of expectations. The count is conservative. Some names vary between runs.
  MSpec guards, native dependencies and platform differences affect coverage.
- The runner normally exits successfully after collecting all file outcomes,
  even if specs fail. Use `--strict` to fail on any example failure, error,
  incomplete file or an engine with no passes. The strict smoke suite also
  requires 60 passes and 128 expectations per runtime and 60 shared passes
  when comparing both. This catches accidental loss of coverage.
- `summary.json` contains totals, selected core directories and per-file
  arrays in the order given by `file_columns`. The `skip` column counts
  skipped and unimplemented examples. The separate `skips` field counts
  skip events reported by MSpec.

The read-only container runs as UID 65534 without network access, with a
temporary writable filesystem and a process limit. Each child has CPU,
address space, file size and elapsed-time limits. The defaults are three
jobs on a multi-core host and 12 seconds per file. Adjust `--jobs` and
`--timeout` for a slower machine. Some CRuby examples also fail in this
environment. The harness retains those results.

## Publish a full snapshot

```sh
tools/rubyspec/run --offline --report --jobs 4 --timeout 60 --out /tmp/blood-ruby-spec
python3 tools/rubyspec/examples.py --from-run /tmp/blood-ruby-spec
```

This requires `bin/blood-ruby`, both engines and the full inventory. It writes
`results/rubyspec.md` and `results/rubyspec.json` after verifying the engine
and harness stayed unchanged. The JSON records source commits, SHA-256
digests, the container image, versions and run settings. Keep the verbose
per-example logs local.

The second command writes [the public example rows](../../results/rubyspec-examples.json).
It checks that the local summary matches the published report, then aligns
descriptions by occurrence and verifies the outcome, expectation and shared
counts for every file. Each row has four fields — description, occurrence
starting at 1, Blood Ruby result and CRuby result. A result is a verdict
paired with an expectation count, or `null` if the engine reported no such
example. Diagnostic text stays in the local output directory. The
[descriptions](../../notices/RubySpec-LICENSE.txt) come from the pinned RubySpec revision.

To update the pins, change the revisions and
independently verified checksums in `run` together and review any changes to
the inventory and smoke expectations.

## Compare local builds

Keep a baseline directory and use a separate directory for each build.
A full baseline also works for a focused follow-up.

```sh
tools/rubyspec/run --offline --blood-only --out /tmp/spec-before
tools/rubyspec/run --offline --blood-only --binary bin/dev --out /tmp/spec-after core/array library/pathname
tools/rubyspec/compare /tmp/spec-before /tmp/spec-after --strict
```

The comparison checks the pinned sources, image, harness and timeout. It
counts passes from completed files by path, example description, occurrence
and expectation count. A file that starts completing can contribute every
passing example in that file. An expectation count change appears as a lost
pass and a gained pass. The report marks these pairs with `±` and lists
the old and new counts under `expectation_changes` in JSON. The separate
`pass_delta` counts examples that started or stopped passing, plus the
numbers that passed both times with more or fewer assertions. For example,
a longer `Encoding.list` can increase an example’s assertion count while
its verdict stays the same. The `--strict`
flag still exits nonzero on any lost pass or newly
incomplete file, even when the pass total grows. `--json` lists every change.
Use `--engine ruby` to check for drift in the reference run.

## Compare released examples on the site

**Newly counted passes** uses the same completed-file rule and positive
expectation counts as `pass_delta`. It includes previously incomplete files.
**Changed expectations** shows cases that passed twice but executed a
different number of checks. Both filters show the previous Blood Ruby
result below the current example. The shared count compares each run with
its own CRuby run, so these three numbers can change independently.

The [0.12 rerun](../../results/rubyspec-v0.12.0.md) and 0.13 use a 60-second
limit per file. The reporter now loads JSON after the examples run. The
published 0.12 tag predates that change. To rebuild the projection, use
the 0.12 examples collected by the current harness and shipped with 0.13.

```sh
temp=$(mktemp -d)
gh release download v0.13.0 --repo Spaceghost/blood-ruby \
  --pattern rubyspec-examples-v0.12.0.json --dir "$temp"
echo "1cf25442839a72b610ae42998120543e32166e060d4e978ad08970cbd3af29e5  $temp/rubyspec-examples-v0.12.0.json" | sha256sum -c -
python3 site/spec-baseline.py --previous-examples "$temp/rubyspec-examples-v0.12.0.json" \
  < results/rubyspec-v0.12.0.json > site/public/spec-base.json
```

The projection checks both example exports against the associated reports.
It records only the row indices that changed, the previous result and lost
pass counts. The browser loads descriptions on demand from the current
shards. `site/check-build.py` checks the two example digests, the row
positions and the change totals before publication.
