# blood-ruby

[![blood-ruby, a Ruby interpreter written in Blood](site/public/blood-ruby.png)](https://spacegho.st/blood-ruby)

An experimental Ruby interpreter written in [Blood](https://blood-lang.org/).
[Try it in the browser](https://spacegho.st/blood-ruby#play) or use the native CLI.
Both builds execute the same register bytecode. No installed Ruby is needed to run them.

[Watch the announcement](https://spacegho.st/blood-ruby#film) ·
[Read the Ruby behind the film](site/public/film/announce.rb.txt) ·
[Replay the latest benchmarks](https://spacegho.st/blood-ruby/live.html) ·
[Check RubySpec coverage](results/rubyspec.md)

Development on `main` targets 0.13. The [Rails JSON endpoint](tools/rails/controller.rb)
now runs with `blood-ruby -rrails` in the test bundle. It uses the default
[map adapter](tools/rails/README.md#what-the-three-experiments-establish)
for concurrent-ruby 1.3.8. Set `BLOOD_RUBY_CONCURRENT_MAP=0` to turn it off.
The Linux CLI also runs Active Record 7.2.4 with the [sqlite3 gem](#sqlite-on-linux).
A [second Rails endpoint](tools/rails/open_issues.rb) reads four open issues
from Redmine's test database. A new [Nokogiri adapter](#nokogiri-on-linux)
provides XML and HTML4 support for the installed Rails bundle.

The development CLI now [boots Redmine 6.1.7](tools/rails/README.md#standalone-redmine-pages)
and renders six anonymous pages through Rails 7.2.4 with the optional Linux
bridges. The check compares all HTML with CRuby after normalizing only the
random suffixes on form names. See the [first standalone comparison](results/pages.md)
for timings and memory.

The same standalone CLI also ran [six upstream Redmine test files](tools/rails/README.md#standalone-redmine-tests).
It matched CRuby on [1,051 tests and 4,167 assertions](results/redmine-vm.json)
with the same three skips and no failures or errors. The tests exercise
account access, issue edits, project permissions, mail and exports.
They cover a subset of the application.

The release results below and the [browser build](https://spacegho.st/blood-ruby#play)
use [the 0.12.0 release](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.12.0).

**0.12.0** adds a real Rails JSON endpoint to the [compatibility checks](#rails-status),
runs `active_support/all` directly and gains [1,035 RubySpec passes](#rubyspec).
The [paired timings](results/README.md) show both elapsed and CPU time,
including where memory or execution costs increased.

## Build

Install [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25)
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

### Command line and child processes

Run a program once per input record with `-n` or edit and print each
record with `-p`. Use `-a` to split the line into `$F` and `-F` to choose
the field separator. This example prints the two names in uppercase.

```sh
printf 'Rose,4.25\nOval,2.75\n' | bin/blood-ruby -lanF, -e 'print $F.first.upcase'
```

As in [Ruby 3.4](https://docs.ruby-lang.org/en/3.4/Kernel.html#method-i-open),
`Kernel.open` can run a command when its argument starts with a pipe.
Use `File.open` for filenames from another person.

The native executable also supports `-0`, `-s`, `-S`, `-x`, `-C`, encoding and
warning switches, and a restricted set of options in `RUBYOPT`. Run
`ruby tools/test-cli.rb` for the supported combinations. On Linux programs
can use `system`, `spawn`, `Process.wait`, `IO.pipe`, `IO.popen` and command
substitution with backticks or `%x{...}`. Prefer array arguments when passing
data to a subprocess. A command string with
shell metacharacters may invoke the shell. The browser sandbox has no
process API.

### Bundled standard libraries

[Cut list](https://spacegho.st/blood-ruby?example=cuts#play) reads CSV and
renders a Unicode chart with ERB. [Wire format](https://spacegho.st/blood-ruby?example=wire#play)
decodes a Windows-1252 label, puts it in a URL and round-trips the
payload through Base64. The same libraries work in the native CLI.

```sh
printf 'Rose,4.25\nOval,2.75\n' | bin/blood-ruby -rcsv -e '
  ARGF.each_line do |line|
    cut, carats = CSV.parse_line(line)
    printf "%-10s %6.2f ct\n", cut, carats.to_f
  end'
```

Both builds carry 83 Ruby source files from [22 pinned gems](tools/stdlib-gems.sha256).
The loader searches local paths and installed gems first, then inflates
individual bundled files on demand. A bundled file’s `require_relative`
stays inside its own source tree. The [licenses](notices/StandardLibrary-LICENSES.txt)
and generated table are checked in. An ordinary build needs no host Ruby.
Loading a network library such as `net/http` does not enable live connections.

To reproduce the table, run `ruby tools/stdlib.rb --check`. Add `--offline`
to use only cached archives. Each archive is checked against the manifest
before reading the Ruby sources. These commands compare the built interpreter
with your local Ruby.

```sh
ruby tools/test-input.rb
ruby tools/test-process.rb
ruby tools/test-format.rb
ruby tools/test-single-byte.rb
ruby tools/test-dump.rb
```

### Gem installation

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
Git and path sources, and general native extension builds.

`require "bundler/setup"` uses installed registry versions from `Gemfile.lock`
without executing the Gemfile. Explicit `Bundler.require` **runs your Gemfile
as trusted Ruby code**. It loads the default group or named groups, respects
`BUNDLE_WITHOUT`, `require: false` and alternate entry points, and checks
versions against the installed bundle. It never installs missing dependencies.
On `main`, the `Gem` constant is visible at startup and the VM loads the
RubyGems API on first use. Use `--disable-gems` to skip automatic gem
discovery or `--enable-gems` to load the API eagerly. The API includes
`Gem::Version`, `Gem::Requirement`, `Gem::Platform`, method wrappers from
`Gem::Deprecate` and a view of active gems through
`Gem.loaded_specs`. Run `ruby tools/test-gem-versions.rb` to check the comparison
rules against the installed RubyGems version. Installation alone
doesn't guarantee a library runs. Run `tools/test-packages.sh --online` to
test offline installs and the live Bloodshot release with both interpreters.

The installer never runs a gem's `extconf.rb`. It accepts the matching
`blood-ruby-inflector` source gem because its routines are built into the
interpreter. Two pinned packages, `cgi` 0.5.2 and `erb` 6.1.0, can use
their Ruby implementations. `blood-ruby gem install bigdecimal -v 4.1.4`
installs the Ruby portion of that release. The VM supplies the decimal methods
it requests through `require "bigdecimal.so"`. It never loads a CRuby
shared object. Other extensions need explicit support.

### SQLite on Linux

On the development branch, install the distribution's SQLite 3 runtime
library (`libsqlite3.so.0`). Then use the pinned upstream gem.

```sh
blood-ruby gem install sqlite3 -v 2.5.0
blood-ruby -rsqlite3 -e 'SQLite3::Database.open(":memory:") { |db| p db.get_first_value("SELECT 6 * ?", 7) }'
```

The gem handles queries, transactions, result sets and pragmas. A small
[host bridge](src/sqlite_bridge.c) supplies prepared statements, bound
parameters, typed rows and connection management from the system SQLite
library. `SQLite3::SQLITE_LOADED_VERSION` reports that library's version.
The VM closes abandoned handles during garbage collection and at exit.
Use `BLOOD_RUBY_SQLITE=0` to disable the bridge. It is unavailable in the
browser. Extension loading, custom VFS drivers, callbacks such as user-defined
SQL functions, and the backup API remain unsupported.

The [database check](tools/rails/README.md#database-check) compares this
gem and Active Record against CRuby in a container with networking off.

### Commonmarker on Linux

The development VM can use Commonmarker 2.3.2's Ruby interface with the
same Comrak 0.41.0 parser as its upstream extension. Build the optional
library once with Cargo and a C compiler. The interpreter itself still
builds without Rust.

```sh
cargo build --release --locked --manifest-path ext/commonmarker/Cargo.toml
export BLOOD_RUBY_COMMONMARKER_LIB="$PWD/ext/commonmarker/target/release/libblood_ruby_commonmarker.so"
blood-ruby gem install commonmarker -v 2.3.2
blood-ruby -rcommonmarker -e 'puts Commonmarker.to_html("Hello **Ruby**")'
blood-ruby tools/rails/markdown.rb
```

Set that absolute path only to a library you trust. With the variable
unset, Blood Ruby leaves the extension unavailable. The bridge activates
only while the installed gem is loading. It supports HTML, built-in syntax
themes and read-only tree traversal. Node rendering reparses the original
text and selects a node by its position in the traversal. Direct node
construction, mutation and external theme directories remain unsupported.
The [comparison](tools/rails/markdown.rb) exercises the renderer with
Redmine's Markdown options. Rendering alone does not perform Redmine's
separate HTML sanitization step.

### Prism and bcrypt on Linux

On the development branch, the CLI can load Prism 2.3.0 and bcrypt 3.1.22
through two optional libraries. Use Zig to build them once. Each build checks
the SHA-256 of the source gem before extracting it. Pass an existing source
`.gem` as the second argument to build offline.

```sh
tools/build-adapter prism
tools/build-adapter bcrypt
export BLOOD_RUBY_PRISM_LIB="$PWD/bin/libblood_ruby_prism.so"
export BLOOD_RUBY_BCRYPT_LIB="$PWD/bin/libblood_ruby_bcrypt.so"
bin/blood-ruby gem install prism -v 2.3.0
bin/blood-ruby gem install bcrypt -v 3.1.22
bin/blood-ruby -rprism -e 'p Prism.parse("x = 42").value.locals'
bin/blood-ruby -rbcrypt -e 'p BCrypt::Password.create("example").is_password?("example")'
```

Use absolute paths to libraries you trust. Blood Ruby loads each bridge
only for the matching installed gem. Keep the variables unset to disable
these bridges. Neither bridge is available in the browser.

* Prism's C parser feeds the gem's own Ruby deserializer. The bridge
  supports parsing, tokenizing, comments, syntax checks and dumps for
  strings and files. With this option enabled, `require "ripper"` can
  use `Prism::Translation::Ripper`. Its lexer states can differ from
  CRuby's native Ripper. Profiling and streaming input are unsupported.
* bcrypt uses the library shipped in the source gem. The gem's Ruby code
  handles cost selection, salts and password checks. Use its normal
  `BCrypt::Password` API.
* [Run the offline comparisons](tools/rails/README.md#native-gem-checks)
  against the same gems under CRuby. The application check includes
  Rails' source annotation extractor.

### Nokogiri on Linux

The 0.13 development CLI can load Nokogiri 1.19.8 with a
[libxml2 adapter](ext/nokogiri/adapter.c). Build with Zig, GNU Make and
the iconv headers. The build checks the SHA-256 of the
[libxml2 2.15.4 source archive](https://download.gnome.org/sources/libxml2/2.15/).
You can supply the tarball as the second argument for an offline build.

```sh
tools/build-adapter nokogiri
export BLOOD_RUBY_NOKOGIRI_LIB="$PWD/bin/libblood_ruby_nokogiri.so"
bin/blood-ruby gem install nokogiri -v 1.19.8
bin/blood-ruby -rnokogiri -e 'puts Nokogiri::HTML4.fragment("<b>Ruby</b>").at_css("b").text'
```

Use an absolute path to a trusted library. Unset the variable to disable it.
The installed gem handles CSS translation and uses Racc 1.8.1's Ruby parser.
The bridge handles XML and HTML4 documents and fragments, XPath, node
edits and serialization. Keeping a node keeps its document alive. Detached
nodes are retained until the document is collected or the VM exits.
[The comparison scripts](tools/rails/README.md#native-gem-checks)
also cover HTML4 scrubbing with Loofah. CSS selectors can use a handler for
a final custom predicate with a context node and literal string arguments,
including the `:match` selectors used by Rails DOM tests.

This is a subset of Nokogiri. It omits HTML5, XSLT, SAX, schemas, the
streaming reader and general support for user-defined XPath functions. Parse diagnostics retain
one error. Inputs are limited to 32 MiB per operation. The adapter blocks
external resource loading, entity declarations, entity substitution and
huge-document mode. It does not implement every parser flag or DTD API.

### Rails message encryption on Linux

In development builds, `OpenSSL::Cipher` can use the system's
[OpenSSL 3 EVP interface](https://docs.openssl.org/3.0/man3/EVP_EncryptInit/)
for AES-128-CBC and AES-256-CBC. The VM lists each cipher only if the local
provider supplies it. Like the GCM wrapper, it buffers input until `final`.
The CBC wrapper uses the library's default padding. For Rails messages,
[Active Support](https://api.rubyonrails.org/v7.2.4/classes/ActiveSupport/MessageEncryptor.html)
also signs and verifies the ciphertext. CBC alone provides no authentication.

### Files and standard libraries

On Linux the development CLI supports `Process.clock_getres` and
`Process.clock_gettime` with process and thread CPU clocks. To measure
the CPU time spent by the current process, take the difference between
two readings of `Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID, :nanosecond)`.
Use `Process::CLOCK_MONOTONIC` to include time spent waiting.

`File.read` and `File.write` operate on UTF-8 text. `require "json"` provides
single-argument `JSON.parse` and `JSON.generate` backed by Blood's JSON
library. The browser uses a fresh in-memory filesystem on every run. Its clock
starts and stays at the Unix epoch. The [Gzip example](https://spacegho.st/blood-ruby?example=gzip#play) packs 1,800 items
with Marshal, compresses the bytes and verifies the round trip.

The **Scanner** playground uses `require "strscan"` to read a multibyte
marker, then parse a shipment one token at a time. The scanner follows
strscan 3.1.3, including the fixes to literal search offsets and old capture
names. A regular expression can now return character and byte offsets
separately, including for Shift_JIS, Windows-31J, EUC-JP, Big5 and GB18030.

```ruby
m = /(?<name>[a-z]+)/.match("◆ ruby")
p m[:name]             # "ruby"
p m.offset(:name)      # [2, 6]
p m.byteoffset(:name)  # [4, 8]
```

Ordinary expressions use Blood's linear matcher. A bounded PCRE matcher
handles lookaround, backreferences and atomic groups. The VM retains frozen
literals across garbage collections, evaluates interpolated `/o` patterns
once and keeps encoding flags through Marshal round trips.

On `main`, the VM also handles a subset of recursive patterns such as
`/\((?:\g<0>|[^()]++)*\)/`. These patterns use a stack of paired delimiters
and nonrecursive character sets. General recursive subroutines remain
unsupported. Native `Regexp.timeout` and `Regexp.new(..., timeout: seconds)`
check elapsed time between matcher calls and during nested scans. A single
library search can overrun its deadline before the VM raises
`Regexp::TimeoutError`. The browser uses the matcher's work limits only.

The development build exposes 70 encodings through `Encoding.list`, including
UTF-7 as a dummy encoding. It supports `unicode_normalize`,
`unicode_normalize!` and `unicode_normalized?` for NFC, NFD, NFKC and NFKD.
Run these checks after building.

- `ruby tools/test-japanese.rb` checks byte mappings in both directions
  and compares length, scrubbing and transcoding for all 65,536 Big5 byte pairs.
- `ruby tools/test-iso2022.rb` compares ISO-2022-JP and CP50221. It covers
  all 8,836 JIS pairs in two shift modes, state transitions and bad input.
- `ruby tools/test-unicode.rb` covers every Unicode scalar value for CESU-8,
  GB18030, UTF-16LE/BE and UTF-32LE/BE. Pass `bin/blood-ruby UTF-16 UTF-32`
  to exercise byte-order marks.
- `ruby tools/test-case-mapping.rb` checks five case operations on each scalar.
- `python3 tools/normalization.py --test bin/blood-ruby` verifies the generated
  tables and runs 403,420 comparisons from the [Unicode 18 normalization tests](https://www.unicode.org/Public/18.0.0/ucd/NormalizationTest.txt).
  The script checks SHA-256 before using cached data. Use `--offline` to
  require a populated cache or `--write` to regenerate the table.

The **Gzip** playground packs a table of Ruby symbols and integers using
Marshal 4.8, compresses it with Blood's DEFLATE implementation and verifies
the round trip. Only load trusted Marshal records. The codec buffers streams,
limits a single inflated result to 64 MiB and supports the default strategy.
Preset dictionaries and intermediate compression flushes remain unsupported.
Use `ruby tools/test-zlib.rb` for 96 cross-runtime streams in both directions
and `ruby tools/test-marshal.rb` for byte-level wire checks.

Try the [Packet example](https://spacegho.st/blood-ruby?example=packet#play)
to encode and decode a 16-byte record. See the [55 packing spec files](https://spacegho.st/blood-ruby?suite=core&find=pack#rubyspec)
or run them locally with `tools/rubyspec/run --strict core/array/pack core/string/unpack core/string/unpack_spec.rb core/string/unpack1_spec.rb`.

Use `ruby tools/test-pack.rb` to compare binary formats, encodings and
cursor positions against your local Ruby. `Array#pack` and `String#unpack`
support BER integers, single and double precision floats, extended `U`
sequences, Base64, quoted-printable and uuencoding. Block-form `unpack`
yields fields as it decodes them. The `p` and `P` formats store references
in slots owned by the packed string. These slots keep Ruby objects alive
across GC. Their bytes cannot be passed to native code as addresses.

The CLI prefers installed `ipaddr` gems and includes the Ruby source for
[IPAddr 1.2.7](notices/IPAddr-LICENSE.txt) as a fallback. `Socket` and
`Addrinfo` handle numeric and local addresses, service lookup and Linux
socket address packing. Live connections and DNS are unavailable.
`Etc` uses Linux system configuration and local files for users and groups.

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
coefficients and powers of ten. BigMath and some numeric coercions remain
incomplete.

The [Pairs example](https://spacegho.st/blood-ruby?example=pairs#play) combines
an endless range with a price list using `Enumerator.product` and stops its lazy
iterator when even the cheapest cut exceeds the budget.
The [Julia set](https://spacegho.st/blood-ruby?example=julia#play) draws a
fractal with imaginary literals and `Complex#abs2`. Edit `c` to change its
shape. The [Patterns example](https://spacegho.st/blood-ruby?example=patterns#play)
unpacks a shipment using rightward assignment and sorts stones with guarded
array patterns. The same programs run on the CLI.

## Speed up ActiveSupport in an existing app

[Two preview gems](docs/components.md) share the interpreter’s naming and
text routines with CRuby, JRuby and TruffleRuby. Install the default selection
through your Gemfile or enable individual methods in an initializer.

```ruby
source "https://spacegho.st/blood-ruby/" do
  gem "blood-ruby-inflector", "0.12.0", require: false
  gem "blood-ruby-activesupport", "0.12.0"
end
```

The adapter enables 33 methods on CRuby 3.2 and newer, including
`pluralize`, `singularize`, `titleize`, `parameterize`, `squish`,
`transliterate`, `truncate_bytes`, `deep_dup`, `to_query` and
`deep_symbolize_keys`. Version 0.12 also handles I18n placeholders such
as `%{author}` and simple HTML attributes in Action View. Custom
interpolation patterns and attributes needing escaping go through the
host library.
The [defaults](docs/components.md) vary by runtime. CRuby with Psych
5.2.2 also uses a guarded optimization for writing YAML streams.
The Linux x86-64 packages for CRuby and JRuby include compiled code.
TruffleRuby builds from source. Blood Ruby provides
`require "blood_ruby/inflector"` directly.

We timed five ActiveSupport 8.1.4.1 calls that format a Redmine issue card.
They turn the title into a URL slug and a three-word preview, turn a field
name into a label, then call `camelize` and `titleize` on the model name.
For example, `"assigned_to_id".humanize` returns `"Assigned to"`.

| Ruby engine | Rails alone | With the gem | Speedup | Pairs faster |
| --- | ---: | ---: | ---: | ---: |
| CRuby 4.1.0 | 36.39 µs | 2.31 µs | **15.77×** | 4 of 4 |
| JRuby 10.1.3.1 | 17.36 µs | 9.48 µs | **1.83×** | 4 of 4 |
| TruffleRuby 40.1.1 | 52.52 µs | 21.10 µs | **2.49×** | 4 of 4 |

Each time is the median for the five calls together. We ran four pairs of
Ruby processes on the same host, alternating which configuration ran first.
The speedup divides the two medians. These numbers describe the gem on the
listed Ruby engines. [Whole Redmine requests](#rails-status) and the
standalone interpreter have separate measurements.

On CRuby, converting the keys in nested issue data ran **4.53×** as fast for
string keys and **4.15×** for symbol keys. The JVM defaults leave both
operations with Rails. On TruffleRuby, encoding nested query parameters
ran **2.42×** as fast. Long multilingual slugs measured **6.63×** on CRuby,
**1.87×** on JRuby and **1.06×** on TruffleRuby.

The input matters. On JRuby, `tidy_bytes` repaired broken Windows-1252
quotes at **4.19×** the stock rate but handled clean ASCII at **0.38×**.
On CRuby, transliteration of ASCII-only titles measured **0.81×**.
[See the individual timing pairs and controls](results/components.md).

```ruby
"Crème brûlée".parameterize  # => "creme-brulee"
ActiveSupport::Inflector.transliterate("Cafe\u0301")  # => "Cafe"
"app/models/issue.rb".truncate_words(2, separator: "/", omission: "…")
# => "app/models…"
"更新 👩🏽‍💻 · review".truncate_bytes(18, omission: nil)
# => "更新 "
```

On Redmine 6.1.7 with CRuby 3.4.13, the median time for six pages fell
**16.5%**, from 314.71 ms to 262.64 ms. The change in each run
was −13.8%, −18.4% and −21.8%. The [request report](results/redmine.md)
pools 84 rounds per configuration in 48 separate processes. All six
routes returned the expected page structure. All 51 YAML streams in the
extra check matched in every process.

With the YAML change off, the adapter took 305.32 ms (−3.0% vs stock).
YAML alone took 264.44 ms (−16.0%). Most of the improvement
depends on the guarded Psych 5.2.2 change. In the separate replay of
Redmine calls, `pluralize` ran 6.01× as fast and `singularize` ran
7.16× as fast. [Compare page results with 0.11](https://spacegho.st/blood-ruby?rails=pages#rails).

[Compare the three hosts](results/components.md) · [Install just one method](docs/components.md#enable-one-method)

## Rails status

[Run the Redmine experiment](tools/rails/README.md) or
[see the measurements](results/redmine.md). Redmine 6.1.7 uses Rails 7.2.4
and an in-process SQLite database with its own fixtures. The isolated runner
tests three questions.

- Can the interpreter compile and execute real Ruby libraries? It runs
  Redmine's permission mapper and diff/patch code, plus ActiveSupport
  text filters, nested keys, grouping, concerns and the standalone Rails inflector.
  It checks 13 inflections on 256 model names with and without the adapter.
  A separate check installed both source gems alongside seven locked dependencies
  and matched all 194 observations before, during and after enabling 31 methods.
  With the adapter, Blood Ruby ran the four inflector calls 2.00× as fast,
  text filtering 5.79× as fast and nested key conversion 3.51× as fast.
  Starting a fresh process takes longer with the adapter on all three tasks.
  Blood Ruby matched CRuby on
  71,223 scalar values across all 50 locale files, and on decimal operations
  using BigDecimal 4.1.4 in both the locked bundle and a clean gem home.
  The interpreter compiles all 348 Redmine, 281 ActiveSupport and 151
  Railties files accepted by CRuby. A wider scan compiles 6,236 of 6,236
  installed gem library files, including Rails. Rouge renders the same
  Ruby sample to HTML on both engines. Rails' gzip wrapper round-trips
  11,000 bytes. On 0.12, default Redmine startup stops on recursive locking
  in concurrent-ruby's synchronized map.
  With the optional [map adapter](tools/rails/README.md#what-the-three-experiments-establish),
  Redmine reaches the `roadie-rails` dependency during `Bundler.require`.
  On 0.12, Nokogiri's native extension blocks full boot.
- Can a Rails app use part of the VM today? The opt-in adapter runs
  inside CRuby. Stock and component runs use the same six Redmine test files.
- Does the component speed up the app? The runner times both a replay of
  traced ActiveSupport calls and six complete Rack requests. The two measurements
  have different scopes.

### Warm interpreter performance

For each task, four processes loaded the same original Ruby files, ran
ten warmup calls and measured nine loops. The standalone 0.12 interpreter
cut elapsed time on all seven tasks, and CRuby still took less time on each.
Here are the [median microseconds per call](https://spacegho.st/blood-ruby?rails=warm&against=previous#rails).
The older VM ran again on this host alongside 0.12.

| Operation | CRuby 3.4.13 | Blood Ruby 0.11 | Blood Ruby 0.12 | Change from 0.11 |
|---|---:|---:|---:|---:|
| Redmine permission lookup | 3.860 | 11.928 | 8.338 | −30.1% |
| Redmine diff and patch | 15.199 | 61.193 | 35.187 | −42.5% |
| Text filters | 12.865 | 17.081 | 16.402 | −4.0% |
| Nested keys | 16.335 | 59.012 | 28.534 | −51.6% |
| Grouping | 4.381 | 6.890 | 5.850 | −15.1% |
| Concern | 0.763 | 2.420 | 1.770 | −26.9% |
| Rails inflector | 53.845 | 333.319 | 131.023 | −60.7% |

A separate [ActionController request](https://spacegho.st/blood-ruby?rails=api#rails)
took 376.02 µs on Blood Ruby and 102.00 µs on CRuby. Both returned the
expected HTTP 200 response and JSON body. This check preloads RubyGems,
Monitor and the map adapter on Blood Ruby. It has no database or templates.

[Inspect the samples](results/redmine.json) ·
[Explore timings](https://spacegho.st/blood-ruby#rails) ·
[Install a component](docs/components.md)

## Inside the VM

The lexer and recursive-descent parser produce an indexed syntax tree.
The compiler interns names, allocates registers and emits one instruction
stream per method or block. The VM uses explicit frames, captures shared
locals in closures and traces live objects with a mark-and-sweep collector.
Blood's first-party regex package is pinned in `package.lock`.

In 0.12 a method call site remembers the last receiver class and method.
Redefining a method or changing a class hierarchy invalidates cached
dispatch. Simple fixed-arity Ruby calls can start with a lighter frame.
The compiler combines common adjacent bytecodes, and numeric operations
specialize after repeated matches. A different operand type, integer
overflow or a redefined operator returns control to regular Ruby dispatch.
The floating-point path preserves division by signed zero and NaN comparisons.
Object identity for separately boxed floats with identical NaN bits or
negative zero can still differ from CRuby.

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
tools/rubyspec/check-context --offline
tools/rubyspec/run --offline core/string
tools/rubyspec/run --offline library/stringscanner
tools/rubyspec/run --offline --report --out /tmp/blood-ruby-spec
python3 tools/rubyspec/examples.py --from-run /tmp/blood-ruby-spec
```

The [file explorer](https://spacegho.st/blood-ruby#rubyspec) can filter for
[newly complete files](https://spacegho.st/blood-ruby?change=finished#rubyspec)
or [more matching passes](https://spacegho.st/blood-ruby?change=gain#rubyspec)
since 0.11.0. The [newly counted passes](https://spacegho.st/blood-ruby?change=new#rubyspec)
and [changed expectations](https://spacegho.st/blood-ruby?change=checks#rubyspec)
views show the previous result for each affected example.
Expand **Compare examples** to see each engine’s verdict
and expectation count. Share the current selection, including
[examples without a shared pass](https://spacegho.st/blood-ruby?spec=language/lambda_spec.rb&examples=unmatched#rubyspec),
or download [all example rows](results/rubyspec-examples.json).
For an example-by-example regression check, save both runs with `--out`
and use [`tools/rubyspec/compare --strict`](tools/rubyspec/README.md#compare-local-builds).

In 0.12.0, **24,983 examples** passed on both engines with equal positive
expectation counts, up from 23,950. Blood Ruby recorded **25,114 passes**,
1,863 failures, 4,582 errors and 332 skips. It finished 3,652 of 3,798 files.
The other 146 failed to load completely. No process crashed or timed out.

Compared with the [0.11.0 baseline](results/rubyspec-v0.11.0.md), Blood Ruby
gained 1,035 passing examples and lost none. Of these gains, 850 previously
errored, 176 failed and nine came from the newly completed
[Enumerator::Product file](https://spacegho.st/blood-ruby?spec=core/enumerator/product/each_spec.rb#rubyspec).
The `Symbol.all_symbols` example still passed and checked nine more symbols.
The 21 reporter controls and three [shared context checks](tools/rubyspec/check-context)
run separately on both interpreters and stay outside the upstream totals.

The [printf family](https://spacegho.st/blood-ruby?find=printf#rubyspec)
covers named and numbered arguments, padding, radix conversion and
decimal and hexadecimal floats. The [IO copy tests](https://spacegho.st/blood-ruby?spec=core/io/copy_stream_spec.rb#rubyspec)
exercise offsets, partial writes, ownership and error handling.

Both engines matched on all 116 examples in
[pattern_matching_spec.rb](https://spacegho.st/blood-ruby?spec=language/pattern_matching_spec.rb&examples=all#rubyspec),
all 169 in [core/complex](https://spacegho.st/blood-ruby?find=core/complex/#rubyspec)
and all 38 for [Module#refine](https://spacegho.st/blood-ruby?spec=core/module/refine_spec.rb&examples=all#rubyspec).
A [separate arithmetic check](tools/test-complex.rb) compares 9,768 mixed
numeric results and exceptions against CRuby, rounding nonzero finite
floats to eleven decimal places. Gaps remain in lambdas, command-line
options and many standard libraries.

The report covers language, core, library and command-line specs. A match
requires the same example description, occurrence and expectation count
in a complete file on both engines. RubySpec complements the smaller CRuby
bootstrap checks in the runtime comparison.

One version difference appears when a block freezes its own array during
`Array#fill`. Blood Ruby follows CRuby 4.1 and raises `FrozenError` before
the next write. CRuby 3.4.13 continues to fill that array.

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

The [upstream update for Blood 0.0.25](https://github.com/alexanderop/blood-motion/pull/1)
includes a refreshed starter lockfile. The animated ruby rendered 60 frames
with audio and captions on that toolchain.

## Repeated binary appends

The [append benchmark](tools/benchmark-append.rb) adds four bytes and a byte-valued
integer to the same string each iteration. Every run checks every byte
after timing. The optimized builds ran in pairs on one CPU. These are
medians of five processes per size, excluding startup and verification.

| Output bytes | 0.11.0 | 0.12.0 |
| ---: | ---: | ---: |
| 5,000 | 0.2060 ms | 0.2143 ms |
| 10,000 | 0.4476 ms | 0.4072 ms |
| 20,000 | 0.7906 ms | 0.8127 ms |

Both versions append in place when they can preserve the encoding. Doubling
the output took roughly twice as long. The [0.6.0 to 0.7.0 comparison](results/append-v0.7.0.json)
shows the original change to this loop. See the [Redmine report](results/redmine.md)
for complete Rails requests.

```sh
python3 tools/compare-append.py /path/to/v0.11.0/blood-ruby bin/blood-ruby
```

[Raw timings and executable hashes](results/append.json)

## Compare the runtimes

[Read the four-way report](results/README.md) or
[explore the measurements](https://spacegho.st/blood-ruby#compare).
The sample includes startup, recursion, integer and floating-point loops,
a sieve, collection operations, method dispatch, strings and allocation.

On this host [repeated Fibonacci](https://spacegho.st/blood-ruby?metric=batch&program=fibonacci#compare)
took 252.30 ms on 0.12 versus
451.72 ms on 0.11. CRuby took 94.39 ms. [Mandelbrot](https://spacegho.st/blood-ruby?metric=batch&program=floats#compare) took 17.60 ms on
0.12, 69.66 ms on 0.11 and 24.94 ms on CRuby. Each figure is the
median per repetition across seven processes running ten copies each.

The array allocation loop used 6.0% more CPU time per repetition on
0.12 and its elapsed time rose 0.2%. Median peak RSS in the separate
single-invocation tests rose by 3.8% to 7.1% across the ten programs.
Other processes share the machine, so small differences can reflect
scheduling noise. [See the paired data](results/README.md).

The 0.12 reference builds use [CRuby 4.1.0](https://github.com/ruby/ruby/tree/v4_1_0)
without YJIT or ZJIT, [mruby 4.1.1](https://github.com/mruby/mruby/tree/4.1.1)
and [tenderlove's ZRuby from main at cd02b5b](https://github.com/tenderlove/zruby/tree/cd02b5bc71523aca1caf854b6f68cf72350886f4)
in ReleaseFast mode. The harness does not substitute one runtime for another.

`make runtimes` builds pinned CRuby, mruby and tenderlove's ZRuby in
`~/.cache/blood-ruby/runtimes`. On `main`, the ZRuby pin is now
[0628073](https://github.com/tenderlove/zruby/tree/0628073e4611d142f368de6735d34c2b286a721e).
The build script downloads and verifies the sources and
the matching Zig toolchain. See `tools/build-runtimes.sh` for versions.
For a strict check on one runtime, use
`python3 tools/bootstrap.py --runtime blood-ruby --require-pass blood-ruby`.
Add `--verbose` to locate mismatches by file and line.

Use `make compare` to check program outputs, run the selected CRuby
bootstrap cases, measure ten Ruby programs and write a report in `results/`.
These tools use Bash, Python 3, a C build toolchain, GNU time and the
reference CRuby's Prism parser. The interpreter itself is written in Blood.

To include the previous release, use its [published Linux binary](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.11.0)
as an additional paired measurement. First build the runtimes and run
`make bootstrap` using the same candidate as both timing runs.

```sh
previous=/path/to/v0.11.0/blood-ruby
python3 tools/benchmark.py --previous "$previous" --runs 15 --output results/single.json
python3 tools/benchmark.py --previous "$previous" --repeat 10 --runs 7 --warmup 1 --rss-runs 0 --output results/batch.json
python3 tools/report.py
```

The order of the two Blood Ruby versions reverses each round. Both run
the same scripts and must match the same output. The interactive charts switch between wall time and CPU time for each
process. A large gap between these values can indicate scheduling delays.

[Play the benchmark film](https://spacegho.st/blood-ruby/live.html) to
scrub through all ten programs and save a WebM in supported browsers.
Choose four runtimes or [compare 0.11 with 0.12](https://spacegho.st/blood-ruby/live.html?compare=releases&metric=batch&program=floats).
The player reads the checked-in results for wall time, CPU time and peak
memory. **Save WebM** renders 30 frames per second even when playback
stutters, using the browser’s VP8 encoder. Where only live capture is
available, **Record WebM** follows the actual screen rate. To animate
fresh timings on your own machine, build the runtimes
and open the loopback URL printed by this command.

```sh
python3 tools/live.py --runs 7
```

Each sample appears after its exit status and output match the reference.
Pass `--repeat 10` for ten runs per process or, for example, select two engines
with `--runtime blood-ruby --runtime cruby`. Add `--previous "$previous"`
to alternate the two Blood Ruby binaries and enable their comparison in
the player. The local server binds only to
127.0.0.1 and serves the player and this run's measurements. Ctrl+C stops it.
Use the regular benchmark command for published results since rendering and
recording can compete for CPU time.

Bootstrap coverage is deliberately narrow. The extractor selects only
top-level literal `assert_equal` pairs from ten CRuby files. A pass on
this set says nothing about the rest of the language or RubyGems.
