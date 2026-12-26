# blood-ruby

[![blood-ruby, a Ruby interpreter written in Blood](site/public/blood-ruby.png)](https://spacegho.st/blood-ruby)

An experimental Ruby interpreter written in [Blood](https://blood-lang.org/).
[Try it in the browser](https://spacegho.st/blood-ruby#play) or use the native CLI.
Both builds execute the same register bytecode. No installed Ruby is needed to run them.

[Watch the announcement](https://spacegho.st/blood-ruby#film) ·
[Read the Ruby behind the film](film/README.md) ·
[Replay the latest benchmarks](https://spacegho.st/blood-ruby/live.html) ·
[Check RubySpec coverage](results/rubyspec.md)

## Build

Install [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23)
and make sure `blood` is on PATH. Run these commands from the project root.

```sh
make build
bin/blood-ruby -e 'p (1..5).map { |n| n ** 2 }'
bin/blood-ruby bench/fibonacci.rb
bin/blood-ruby -c bench/fibonacci.rb
bin/blood-ruby --dump -e 'puts 6 * 7'
echo 'puts ARGV[0]' | bin/blood-ruby - hello
make check test
```

`make wasm` also needs `wasm-ld`. It builds a WASI command that reads
source on stdin. The browser runs it in a disposable Web Worker with a
three-second timeout. The only host calls are read, write and exit.
For a Linux x86-64-v3 build targeting glibc 2.31 or newer, run
`BLOOD_CC="$PWD/tools/portable-cc" make build` with Clang and Zig on PATH.
This uses Blood's LLVM compiler and links against Zig's older glibc sysroot.

## Libraries

```sh
bin/blood-ruby -I lib -r json -e 'p JSON.parse(File.read("results/single.json"))["runs"]'
```

The native CLI searches directories from `-I` and `RUBYLIB`. Use
`require_relative` for a sibling file, `require` to load a feature once
and `load` to run a file again. The native package manager installs pure Ruby
gems without a host Ruby. Try a separate gem home first.

```sh
export GEM_HOME="$PWD/.gems"
export PATH="$PWD/bin:$GEM_HOME/bin:$PATH"
blood-ruby gem install bloodshot
blood-ruby -S bloodshot-rb --version
blood-ruby -rbloodshot -e 'puts Bloodshot::VERSION'
blood-ruby gem list
blood-ruby gem which bloodshot
blood-ruby gem exec bloodshot-rb --demo > contact.blood.txt
```

With no `GEM_HOME`, packages go under `$XDG_DATA_HOME/blood-ruby/gems` or
`~/.local/share/blood-ruby/gems`. `gem env` prints the actual paths.
`GEM_PATH` adds search roots, including existing CRuby homes. The installer
writes a minimal gemspec for CRuby. It reads archive metadata as data,
checks available SHA-256 hashes, rejects links and unsafe paths, and stages
each package before publishing it. Install only code you trust.

Use `gem install --local ./name-1.0.gem` to resolve runtime dependencies from
sibling archives. Online installs use curl for HTTPS and the RubyGems compact
index. `-v '~> 1.2'`, `--pre`, `--source`, `--install-dir`, and
`--ignore-dependencies` are available. The resolver picks the latest compatible
release at each step and reports conflicts. It lacks Bundler's backtracking,
Gemfile evaluation and native extension build system. A limited
`require "bundler/setup"` reads installed registry versions from
`Gemfile.lock`. It does not evaluate groups, install missing dependencies,
or enable Git and path sources. Installation alone
doesn't guarantee a library runs. Run `tools/test-packages.sh --online` to
test offline installs and the live Bloodshot release with both interpreters.

The installer never runs a gem's `extconf.rb`. It accepts the matching
`blood-ruby-inflector` source gem because its routines are built into the
interpreter. Two pinned packages, `cgi` 0.5.2 and `erb` 6.1.0, can use
their Ruby implementations. `blood-ruby gem install bigdecimal -v 4.1.4`
installs the Ruby portion of that release. The VM supplies the decimal methods
it requests through `require "bigdecimal.so"`. It never loads a CRuby
shared object. Other native extensions remain unsupported.

`File.read` and `File.write` operate on UTF-8 text. `require "json"` provides
single-argument `JSON.parse` and `JSON.generate` backed by Blood's JSON
library. The browser uses a fresh in-memory filesystem on every run.

Try the **Invoice** sample in the [playground](https://spacegho.st/blood-ruby#play).
It reads YAML and keeps the prices in base ten through summation and tax rounding.

```ruby
require "yaml"
require "bigdecimal/util"

prices = YAML.safe_load('["19.95", "6.74", "3.30"]')
subtotal = prices.sum(&:to_d)
tax = (subtotal * "0.0825".to_d).round(2, :half_even)
puts (subtotal + tax).to_s("F")  # 32.46
```

Psych handles data such as the Redmine locale files. It does not construct
arbitrary Ruby objects from YAML tags. Decimal arithmetic uses integer
coefficients and powers of ten. BigMath and complex arithmetic are incomplete.

## Speed up ActiveSupport in an existing app

[Two preview gems](docs/components.md) share the interpreter’s naming and
text routines with CRuby, JRuby and TruffleRuby. Install the default selection
through your Gemfile or enable individual methods in an initializer.

```ruby
source "https://spacegho.st/blood-ruby/" do
  gem "blood-ruby-inflector", "0.4.0", require: false
  gem "blood-ruby-activesupport", "0.4.0"
end
```

The adapter supports 20 operations including `pluralize`, `singularize`,
`titleize`, `parameterize`, `squish`, `remove` and `truncate_bytes`. Linux x86-64 packages for CRuby and JRuby
include compiled code. TruffleRuby builds from source. The interpreter
also provides `require "blood_ruby/inflector"` directly.

On ActiveSupport 8.1.4.1, a five-call workload built from Redmine issue data
ran **13.03×** faster on CRuby 4.1.0, **2.13×** on JRuby 10.1.3.1 and
**1.79×** on TruffleRuby 40.1.1. It generates a slug, summary, label and title.
On the actual Redmine call trace, `pluralize` and `singularize` ran
4.40× and 4.93× faster on CRuby 3.4.13. The six-page Redmine median was
269.09 ms with stock Rails and 255.46 ms with the adapter, 5.1% lower in
this run. The same component was 1.5% slower on the previous run. The
page timings vary more than the individual method timings.

[Compare the three hosts](results/components.md) · [Install just one method](docs/components.md#enable-one-method)

## Rails status

[Run the Redmine experiment](tools/rails/README.md) or
[see the measurements](results/redmine.md). Redmine 6.1.7 uses Rails 7.2.4
and an in-process SQLite database with its own fixtures. The isolated runner
tests three questions.

- Can the interpreter compile and execute real Ruby libraries? It runs
  Redmine's permission mapper and diff/patch code, plus ActiveSupport
  text filters, grouping, concerns and the standalone Rails inflector.
  It checks 13 inflections on 256 model names with and without the adapter.
  The adapter made Blood Ruby’s warm four-call inflector workload 2.99×
  faster and text filtering 5.97× faster. Blood Ruby matched CRuby on
  71,223 scalar values across all 50 locale files, and on decimal operations
  using BigDecimal 4.1.4 in both the locked bundle and a clean gem home.
  The interpreter compiles all 780 files accepted by CRuby in the three
  source sets. Full application boot still stops at `require "ipaddr"`.
- Can a Rails app use part of the VM today? The opt-in adapter runs
  inside CRuby. Stock and component runs use the same six Redmine test files.
- Does the component speed up the app? The runner times both a replay of
  traced ActiveSupport calls and six complete Rack requests. The two measurements
  have different scopes.

[Inspect the samples](results/redmine.json) ·
[Explore timings](https://spacegho.st/blood-ruby#rails) ·
[Install a component](docs/components.md)

## Inside the VM

The lexer and recursive-descent parser produce an indexed syntax tree.
The compiler interns names, allocates registers and emits one instruction
stream per method or block. The VM uses explicit frames, captures shared
locals in closures and traces live objects with a mark-and-sweep collector.
Blood's first-party regex package is pinned in `package.lock`.

See `src/main.blood` for the CLI, `src/parser.blood` and `src/statements.blood`
for syntax, `src/compiler.blood` for lowering, `src/vm.blood` for bytecode
dispatch, and `src/heap.blood` for memory management.

Try arrays, hashes, iterators, modules, inheritance, exceptions, closures,
regular expressions, binary strings, exact rationals and big integers.
File and directory support includes block-scoped `File.open`, `Dir.glob`,
`Pathname`, `FileUtils`, `Tempfile` and `StringIO`. The VM also implements
parts of `Date`, `DateTime`, `Time`, `Digest`, `Random` and `SecureRandom`. See [the host filesystem tests](tools/test-files.sh) for
examples with permissions, links and descriptor cleanup.
Fibers can suspend and resume Ruby frames. Experimental threads share one
interpreter and run cooperatively. They provide no CPU parallelism.
Suspension across some native callbacks is still unsupported.

This is a Ruby subset under active development. Expect differences in
parsing, dispatch, encodings, exception messages and standard library
coverage. Run trusted programs only. Native execution has no resource limits
or security sandbox.

## RubySpec

[Explore individual files](https://spacegho.st/blood-ruby#rubyspec) ·
[Compare the two engines](results/rubyspec.md) ·
[Inspect the per-file data](results/rubyspec.json) ·
[Reproduce the run](tools/rubyspec/README.md)

The suite runs unmodified RubySpec files with upstream MSpec on CRuby 3.4
and Blood Ruby. Start with a small regression check or choose a directory.

```sh
tools/rubyspec/run --quick --strict
tools/rubyspec/run --offline core/string
tools/rubyspec/run --offline --report
```

The [file explorer](https://spacegho.st/blood-ruby#rubyspec) can filter for
newly complete files or changes in the number of matching passes since 0.4.0.
For an example-by-example regression check, save both runs with `--out`
and use [`tools/rubyspec/compare --strict`](tools/rubyspec/README.md#compare-local-builds).

In the 0.5.0 run, **14,150 examples** passed on both engines with equal
expectation counts, up from 10,401 in 0.4.0. Blood Ruby reported 14,238
passes, 2,204 failures, 9,466 errors and 167 skips. It completed 2,735 of
3,798 files. The remaining 1,063 stopped outside an example. No file timed
out. The strict comparison with 0.4.0 found 384 newly complete files and
no lost passes in complete files.

The full report covers language, core, library and command-line specs.
It separates expectations, example results, file errors and timeouts.
The shared-pass count requires a matching description, occurrence and
expectation count in a complete file on both engines. RubySpec complements
the smaller CRuby bootstrap checks in the runtime comparison.

## Bloodshot for Ruby

[Bloodshot](https://github.com/anomalyco/bloodshot) is a film studio written in
Blood. The [bloodshot gem](https://rubygems.org/gems/bloodshot) turns a Ruby program into a Bloodshot
scene. Here is a two-shot demo.

```sh
export GEM_HOME="$PWD/.gems"
gem install bloodshot --no-document
"$GEM_HOME/bin/bloodshot-rb" --demo > contact.blood.txt
bin/blood-ruby gem/examples/contact.rb > proof.blood.txt
cmp contact.blood.txt proof.blood.txt
```

Copy `contact.blood.txt` to `src/examples/flagship/contact.blood` in the separate
Bloodshot checkout. See the [render instructions](gem/README.md). Run `tools/test-gem.sh`
to build and check a local gem, then `tools/gem-matrix.sh` to compare the result
with clean CRuby containers. The [release guide](gem/RELEASE.md) covers version
matching and publishing.

## Blood Motion for Ruby

[Blood Motion](motion/README.md) shares a storyboard between native Blood
vector animation and Bloodshot. The Ruby gem generates animated scene
functions, validates the edit, and writes WebVTT captions. Try the
[two-second animated ruby](motion/examples/strike.rb) on either interpreter.

```sh
gem install blood-motion --clear-sources --source https://spacegho.st/blood-ruby/
blood-motion-rb --demo
blood-motion-rb --scene
```

The native installer also accepts this index. Run
`blood-ruby gem install blood-motion --source https://spacegho.st/blood-ruby/`
then `blood-ruby gem exec blood-motion-rb --demo`.

## Compare the runtimes

[Read the four-way report](results/README.md) or
[explore the measurements](https://spacegho.st/blood-ruby#compare).
The sample includes startup, recursion, integer and floating-point loops,
a sieve, collection operations, method dispatch, strings and allocation.

The reference builds use [CRuby 4.1.0](https://github.com/ruby/ruby/tree/v4_1_0)
without YJIT or ZJIT, [mruby 4.1.1](https://github.com/mruby/mruby/tree/4.1.1)
and [tenderlove's ZRuby from main at c3964b6](https://github.com/tenderlove/zruby/tree/c3964b6d3c1f2d22d7dd8dcc1d66915a681ba26d)
in ReleaseFast mode. The harness does not substitute one runtime for another.

`make runtimes` builds pinned CRuby, mruby and tenderlove's ZRuby in
`~/.cache/blood-ruby/runtimes`. It downloads and verifies the sources and
the matching Zig toolchain. See `tools/build-runtimes.sh` for versions.
Use `make compare` to check program outputs, run the selected CRuby
bootstrap cases, measure ten workloads and write a report in `results/`.
These tools use Bash, Python 3, a C build toolchain, GNU time and the
reference CRuby's Prism parser. The interpreter itself is written in Blood.

[Play the benchmark film](https://spacegho.st/blood-ruby/live.html) to
scrub through all ten programs, switch between the two datasets and save
a WebM recording in supported browsers. The public player reads the checked-in
results. To animate fresh timings on your own machine, run the following
after building the runtimes and open the loopback URL it prints.

```sh
python3 tools/live.py --runs 7
```

Each sample appears after its exit status and output match the reference.
Pass `--repeat 10` for ten runs per process or, for example, select two engines
with `--runtime blood-ruby --runtime cruby`. The local server binds only to
127.0.0.1 and serves the player and this run's measurements. Ctrl+C stops it.
Use the regular benchmark command for published results since rendering and
recording can compete for CPU time.

Bootstrap coverage is deliberately narrow. The extractor selects only
top-level literal `assert_equal` pairs from ten CRuby files. A pass on
this set says nothing about the rest of the language or RubyGems.
