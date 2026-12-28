# blood-ruby

[![blood-ruby, a Ruby interpreter written in Blood](site/public/blood-ruby.png)](https://spacegho.st/blood-ruby)

An experimental Ruby interpreter written in [Blood](https://blood-lang.org/).
[Try it in the browser](https://spacegho.st/blood-ruby#play) or use the native CLI.
Both builds execute the same register bytecode. No installed Ruby is needed to run them.

[Watch the announcement](https://spacegho.st/blood-ruby#film) ·
[Read the Ruby behind the film](site/public/film/announce.rb.txt) ·
[Replay the latest benchmarks](https://spacegho.st/blood-ruby/live.html) ·
[Check RubySpec coverage](results/rubyspec.md)

[**Release 0.14.0**](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.14.0)
improves method dispatch, including `super`, aliases and forwarded arguments.
It passes [25,897 RubySpec examples with the same checks as CRuby](#rubyspec),
69 more than 0.13. Repeated Mandelbrot and Fibonacci used 18.9% and 16.4%
less CPU time. The integer loop used 8.5% more. [Inspect every pair](#compare-the-runtimes).

The [standalone interpreter](results/pages.md) boots Redmine 6.1.7 on Linux
with Rails 7.2.4, SQLite and [four native adapters](#native-gems-on-linux).
Across CRuby and two Blood Ruby releases, all 756 responses matched after
normalizing random form names. [Six warm requests](#full-redmine-pages)
used 4.0% less CPU than 0.13 but took 6.8% longer on the clock.

Both runtimes ran the same [six upstream Redmine files](tools/rails/README.md#standalone-redmine-tests).
They matched on [1,051 tests and 4,167 assertions](results/redmine-vm.json),
with three identical skips, zero failures and zero errors. The tests cover
account access, issue edits, project permissions, mail and exports.
This is a subset of Redmine's suite.

[Compare the VMs](https://spacegho.st/blood-ruby?rails=app#rails) on complete pages,
an [Active Record query](https://spacegho.st/blood-ruby?rails=issues#rails) or
a [Rails JSON response](https://spacegho.st/blood-ruby?rails=api#rails).
The [ActiveSupport gem](https://spacegho.st/blood-ruby#activesupport) can
also accelerate selected methods inside an existing Ruby installation.
The [paired runtime measurements](results/README.md) show where time or
memory use rose as well as where it fell.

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

### Try an existing script with Blood Ruby

From the source checkout or the extracted [Linux package](docs/linux.md),
run this in a subshell. Replace the last command with your script.

```sh
(
  set -e
  trial=$(mktemp -d)
  trap 'unlink "$trial/ruby" && rmdir "$trial"' EXIT
  ln -s "$PWD/bin/blood-ruby" "$trial/ruby"
  export PATH="$trial:$PATH" GEM_HOME="$HOME/.local/share/blood-ruby/gems"
  export GEM_PATH="$GEM_HOME"
  ruby -rrbconfig -e 'puts RUBY_ENGINE, RbConfig.ruby'
)
```

Scripts using `#!/usr/bin/env ruby` and children started with `ruby` or
`RbConfig.ruby` will use Blood Ruby inside the subshell. An absolute path
like `#!/usr/bin/ruby` still selects that interpreter. Use `ruby gem install`
to install gems separately from your usual Ruby. Exiting restores your
original environment and keeps the gems for the next run. Native extensions need
[compatible adapters](#native-gems-on-linux).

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
The `Gem` constant is visible at startup and the VM loads the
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
it requests through `require "bigdecimal.so"`. For `json` 3.3.2, the VM
supplies a parser and loads the gem's portable generator. This lets
[ActiveSupport 8.1 install from RubyGems](docs/components.md#try-it-in-blood-ruby)
in a fresh gem home. No CRuby shared object is loaded. Other extensions
need explicit support.

### Native gems on Linux

[Download the interpreter with the four adapters](https://github.com/Spaceghost/blood-ruby/releases/download/v0.14.0/blood-ruby-linux-x64-adapters.tar.gz)
for Linux x86-64-v3 with glibc 2.34 or later. See the [quick start](docs/linux.md).

For the same optional libraries as the [standalone Redmine test](tools/rails/README.md#standalone-redmine-tests),
run these commands from the source tree after building Blood Ruby.
You'll need Zig, GNU Make, iconv headers, Cargo and a C compiler.

```sh
tools/build-adapter all
tools/with-adapters gem install prism -v 2.3.0
tools/with-adapters -rprism -e 'p Prism.parse("x = 42").value.locals'
```

The first command builds Prism, bcrypt, Nokogiri and Commonmarker support.
The [launcher](tools/with-adapters) sets four library paths for a single
invocation of `bin/blood-ruby`. Install the gems you use separately. Each
bridge activates when its matching gem loads. To build only one library,
see the individual commands below. The browser cannot load native libraries.

### SQLite on Linux

Install the distribution's SQLite 3 runtime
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

The VM can use Commonmarker 2.3.2's Ruby interface with the
same Comrak 0.41.0 parser as its upstream extension. Build the optional
library once with Cargo and a C compiler. The interpreter itself still
builds without Rust.

```sh
tools/build-adapter commonmarker
export BLOOD_RUBY_COMMONMARKER_LIB="$PWD/bin/libblood_ruby_commonmarker.so"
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

The CLI can load Prism 2.3.0 and bcrypt 3.1.22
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

The CLI can load Nokogiri 1.19.8 with a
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

`OpenSSL::Cipher` can use the system's
[OpenSSL 3 EVP interface](https://docs.openssl.org/3.0/man3/EVP_EncryptInit/)
for AES-128-CBC and AES-256-CBC. The VM lists each cipher only if the local
provider supplies it. Like the GCM wrapper, it buffers input until `final`.
The CBC wrapper uses the library's default padding. For Rails messages,
[Active Support](https://api.rubyonrails.org/v7.2.4/classes/ActiveSupport/MessageEncryptor.html)
also signs and verifies the ciphertext. CBC alone provides no authentication.

### Files and standard libraries

On Linux the CLI supports `Process.clock_getres` and
`Process.clock_gettime` with process and thread CPU clocks. To measure
the CPU time spent by the current process, take the difference between
two readings of `Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID, :nanosecond)`.
Use `Process::CLOCK_MONOTONIC` to include time spent waiting.

`File.read` and `File.write` operate on UTF-8 text. Built-in JSON supports
`parse`, `load`, `dump`, `generate` and `pretty_generate`. Use `load_file`
to read a path. For ActiveSupport 8.1, the CLI can install the upstream
`json` 3.3.2 gem. It pairs Blood's parser with the gem's Ruby generator.
The [integration test](tools/test-installed-json.rb) covers `JSON::Coder`,
decimal precision, callbacks, duplicate keys and Rails HTML escaping.
The browser and `--disable-gems` use the built-in library.

The browser uses a fresh in-memory filesystem on every run. Its clock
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

The VM also handles a subset of recursive patterns such as
`/\((?:\g<0>|[^()]++)*\)/`. These patterns use a stack of paired delimiters
and nonrecursive character sets. General recursive subroutines remain
unsupported. Native `Regexp.timeout` and `Regexp.new(..., timeout: seconds)`
check elapsed time between matcher calls and during nested scans. A single
library search can overrun its deadline before the VM raises
`Regexp::TimeoutError`. The browser uses the matcher's work limits only.

Blood Ruby exposes 70 encodings through `Encoding.list`, including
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
  gem "blood-ruby-inflector", "0.14.0", require: false
  gem "blood-ruby-activesupport", "0.14.0"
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
`require "blood_ruby/inflector"` directly. To run the adapter there,
[install ActiveSupport 8.1.4.1 and the two preview gems](docs/components.md#try-it-in-blood-ruby).

We timed five ActiveSupport 8.1.4.1 calls that format a Redmine issue card.
They turn the title into a URL slug and a three-word preview, turn a field
name into a label, then call `camelize` and `titleize` on the model name.
[Step through the 14 examples](https://spacegho.st/blood-ruby?engine=ruby&workload=issue_card&card=11#activesupport) to see how `"assigned_to_id".humanize` becomes `"Assigned to"` and how the other calls transform the same inputs.

| Ruby engine | Rails alone | With the gem | Speedup | Pairs faster |
| --- | ---: | ---: | ---: | ---: |
| CRuby 4.1.0 | 31.52 µs | 2.20 µs | **14.29×** | 4 of 4 |
| JRuby 10.1.3.1 | 12.97 µs | 5.32 µs | **2.44×** | 4 of 4 |
| TruffleRuby 40.1.1 | 48.47 µs | 17.80 µs | **2.72×** | 4 of 4 |

Each time is the median for the five calls together. We ran four pairs of
Ruby processes per engine, alternating which configuration ran first.
The speedup divides the two medians. These numbers describe the gem on
each host engine. [Whole Redmine requests](#rails-status) and the
standalone interpreter have separate measurements.

On CRuby, converting the keys in nested issue data ran **5.04×** as fast
for string keys and **4.17×** for symbol keys. JRuby and TruffleRuby
leave those two operations to Rails. Creating long multilingual URL
slugs measured **7.73×** on CRuby, **2.01×** on JRuby and **1.52×**
on TruffleRuby. All four pairs were faster on each engine for those slugs.

Results depend on the input and the engine. Nested `to_query` on CRuby
took 14.83 µs with Rails alone and 17.25 µs with the gem. It was faster
in two pairs and slower in two. Transliteration of ASCII titles on JRuby
measured 0.72×, with one pair faster and three slower. On TruffleRuby
short multilingual transliteration measured 0.83× and long text measured 1.28×.
These are wall times on a shared machine. Inspect the individual pairs
before attributing small differences to the adapter.
[See the individual timing pairs and controls](results/components.md).

```ruby
"Crème brûlée".parameterize  # => "creme-brulee"
ActiveSupport::Inflector.transliterate("Cafe\u0301")  # => "Cafe"
"app/models/issue.rb".truncate_words(2, separator: "/", omission: "…")
# => "app/models…"
"更新 👩🏽‍💻 · review".truncate_bytes(18, omission: nil)
# => "更新 "
```

On Redmine 6.1.7 with CRuby 3.4.13, the six warm pages took **289.90 ms**
with stock Rails and **250.65 ms** with the full adapter (−13.5%).
The four separate comparisons were −9.0%, −15.0%, −17.5% and −8.4%.
Boot took 2.96 s with stock Rails and 3.06 s with the adapter.
The [request report](results/redmine.md) pools 112 rounds per configuration
in 64 processes. Each group installed the two source gems against the
static library used in the upstream Redmine tests. All six routes returned
the expected page structure.

The [Psych 5.2.2 change alone](https://spacegho.st/blood-ruby?rails=pages&config=yaml#rails)
took 249.36 ms (−14.0%). It avoids a redundant `require "stringio"` on
each write. All 51 YAML streams in the extra check matched in every process.
With YAML off, the other methods together took 292.83 ms (+1.0%).
A separate replay of Redmine calls measured 6.96× for `pluralize` and
7.73× for `singularize`. These method timings do not predict page speed.
[Compare the CRuby adapter with 0.13](https://spacegho.st/blood-ruby?rails=pages#rails).

[Compare the three hosts](results/components.md) · [Install just one method](docs/components.md#enable-one-method)

## Rails status

[Run Redmine with the prebuilt release](tools/rails/README.md#run-the-release-without-compiling) or
[inspect the raw samples](results/pages.json). Blood Ruby 0.14 boots
Redmine 6.1.7 on Rails 7.2.4 with the [four native libraries](docs/linux.md)
and a local SQLite database. The smaller CLI loads Rails directly but stops
at Nokogiri when booting Redmine. It now handles concurrent-ruby’s
synchronized map by default.

### Full Redmine pages

We ran CRuby and two Blood Ruby releases in all six possible orders.
Each process loaded the app with its own copy of the same database,
visited all six pages once and served six more rounds. All 756 responses
matched in status, content type and HTML after replacing random suffixes
on form names. The ActiveSupport accelerator stayed off.

| Stage | CRuby 3.4.13 | Blood Ruby 0.13 | Blood Ruby 0.14 |
|---|---:|---:|---:|
| Load the Rails environment | 2.97 s | 2.44 s | 2.30 s |
| First six requests | 2.38 s | 3.04 s | 3.02 s |
| Six warm requests, wall time | 381.64 ms | 704.13 ms | 751.72 ms |
| Six warm requests, CPU time | 288.76 ms | 565.89 ms | 543.42 ms |
| Median peak RSS | 180.9 MiB | 294.4 MiB | 294.4 MiB |

[Warm CPU time](https://spacegho.st/blood-ruby?rails=app&timer=cpu&against=previous#rails)
fell in five of six groups. The median was down 4.0% overall, with
a 6.1% drop on the issue list and a 0.6% rise on the issue detail page.
[Elapsed time](https://spacegho.st/blood-ruby?rails=app&timer=wall&against=previous#rails)
rose 6.8%. On this host 0.14 still needed 1.88× the CPU time and
1.97× the wall time of CRuby for a warm round.

These [measurements](results/pages.md) cover anonymous reads against
Redmine fixtures, one process at a time without network access.
The sqlite3 gem used SQLite 3.47.2 on CRuby and 3.40.1 on Blood Ruby.
The [separate upstream tests](results/redmine-vm.json) include writes
and signed-in requests. These checks cover six test files.

Two smaller [request tests](results/redmine.md) isolate parts of the stack.
The [open issues endpoint](https://spacegho.st/blood-ruby?rails=issues#rails)
queries the fixture database through Active Record. It took 2.70 ms on
Blood Ruby and 1.25 ms on CRuby. The [JSON endpoint](https://spacegho.st/blood-ruby?rails=api#rails)
uses ActionController without the database or views. It took 354.80 µs on
0.13, 308.47 µs on 0.14 and 127.94 µs on CRuby. CPU time per request fell
from 300.74 to 281.23 µs on Blood Ruby. Both releases loaded Rails directly.
All three runtimes returned the expected HTTP 200 response and JSON body.

### Warm interpreter performance

Each of four processes per runtime loaded the same original Ruby files,
ran ten warmup calls and measured nine loops. The table gives [median
wall microseconds per call](https://spacegho.st/blood-ruby?rails=warm&against=previous#rails)
without the ActiveSupport accelerator. Both Blood Ruby releases and CRuby
ran on the same CPU.

| Operation | CRuby 3.4.13 | Blood Ruby 0.13 | Blood Ruby 0.14 | Change from 0.13 |
|---|---:|---:|---:|---:|
| Redmine permission lookup | 3.904 | 4.813 | 4.989 | +3.6% |
| Redmine diff and patch | 15.425 | 35.618 | 36.210 | +1.7% |
| Text filters | 11.778 | 13.963 | 13.642 | −2.3% |
| Nested keys | 17.875 | 28.653 | 29.675 | +3.6% |
| Grouping | 6.444 | 5.544 | 5.293 | −4.5% |
| Concern | 1.180 | 2.056 | 2.185 | +6.3% |
| Rails inflector | 58.897 | 135.721 | 131.066 | −3.4% |

The [CPU samples](https://spacegho.st/blood-ruby?rails=cpu&task=inflector&against=previous#rails)
show 113.56 µs for the inflector, down from 119.96 µs. Diff and patch
rose from 35.43 to 36.01 µs. CRuby used 53.93 and 15.50 µs respectively.
On Blood Ruby the optional adapter sped up the four inflector calls by
2.40×, text filtering by 9.51× and nested key conversion by 4.27×
in warm processes. Loading it cost more time for all three when starting
a fresh process.

Blood Ruby compiled all 6,236 gem library files in the scan and matched
CRuby on 71,223 values in 50 locale files and 13 inflections of 256 model
names. A separate install checked 194 observations before, during and
after enabling 31 methods. [Installation instructions](docs/components.md)
and [detailed results](results/redmine.md) include the locked versions.

## Inside the VM

The lexer and recursive-descent parser produce an indexed syntax tree.
The compiler interns names, allocates registers and emits one instruction
stream per method or block. The VM uses explicit frames, captures shared
locals in closures and traces live objects with a mark-and-sweep collector.
Blood's first-party regex package is pinned in `package.lock`.

A method call site remembers the last receiver class and method.
Redefining a method or changing a class hierarchy invalidates cached
dispatch. Simple fixed-arity Ruby calls can start with a lighter frame.
The compiler combines common adjacent bytecodes, and numeric operations
specialize after repeated matches. A different operand type, integer
overflow or a redefined operator returns control to regular Ruby dispatch.
The floating-point path preserves division by signed zero and NaN comparisons.
Object identity for separately boxed floats with identical NaN bits or
negative zero can still differ from CRuby.

In 0.14, more Ruby calls stay on the VM's frame stack, including calls
through `super`, `send` and `define_method`. An alias can report the original
name with `__method__` and the invoked name with `__callee__`, including in
a block that outlives the call. The VM also recognizes short guard clauses,
memoized returns and integer counters inside floating-point loops.
[Dispatch](tests/dispatch_frames.blood), [super](tests/dispatch_super.blood),
[argument forwarding](tests/forwarded_calls.blood) and [guard clauses](tests/guarded_returns.blood)
have dedicated regression tests.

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
tools/rubyspec/run --offline --report --jobs 4 --timeout 60 --out /tmp/blood-ruby-spec
python3 tools/rubyspec/examples.py --from-run /tmp/blood-ruby-spec
```

The [file explorer](https://spacegho.st/blood-ruby#rubyspec) can filter for
[newly complete files](https://spacegho.st/blood-ruby?change=finished#rubyspec)
or [more matching passes](https://spacegho.st/blood-ruby?change=gain#rubyspec)
since 0.13.0. The [newly counted passes](https://spacegho.st/blood-ruby?change=new#rubyspec)
and [changed expectations](https://spacegho.st/blood-ruby?change=checks#rubyspec)
views show the previous result for each affected example.
Expand **Compare examples** to see each engine’s verdict
and expectation count. Share the current selection, including
[examples without a shared pass](https://spacegho.st/blood-ruby?spec=language/lambda_spec.rb&examples=unmatched#rubyspec),
or download [all example rows](results/rubyspec-examples.json).
For an example-by-example regression check, save both runs with `--out`
and use [`tools/rubyspec/compare --strict`](tools/rubyspec/README.md#compare-local-builds).

**25,897 examples** passed on both engines with equal positive expectation
counts, up 69 from [0.13.0](results/rubyspec-v0.13.0.md). Blood Ruby
0.14 recorded **26,029 raw passes**, 1,548 failures, 4,037 errors and 329 skips.
It finished 3,662 of 3,798 files. The remaining 136 had load errors. Neither
runtime crashed or timed out. CRuby 3.4.13 recorded 33,155 raw passes,
eight failures, four errors and 350 skips.

The two releases used the same harness and 60-second file limit. In completed
files, 69 previously failing examples passed and none stopped passing.
Of those, 66 cover [CGI HTML helpers](https://spacegho.st/blood-ruby?find=library/cgi/htmlextension/&change=new#rubyspec)
and three cover [method names and aliases](https://spacegho.st/blood-ruby?find=core/kernel/&change=new#rubyspec).
No passing example changed its expectation count.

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
medians of 32 pairs per size, excluding startup and verification. We
expanded the original five-pair check because scheduling delays exceeded
the time spent appending. Each pair reverses the previous pair’s order.

| Output bytes | 0.13.0 | 0.14.0 | Change |
| ---: | ---: | ---: | ---: |
| 5,000 | 0.2431 ms | 0.2471 ms | +1.6% |
| 10,000 | 0.4663 ms | 0.4653 ms | −0.2% |
| 20,000 | 0.9280 ms | 0.9309 ms | +0.3% |

We also built **32 fresh buffers per process** and measured child CPU
time across 32 more pairs per size. Dividing that time by 32 includes
a share of startup, verification and printing. Both versions ran the
same code. Every buffer matched byte for byte.

| Output bytes | CPU per buffer 0.13.0 | CPU per buffer 0.14.0 | Change | Pairs using less CPU |
| ---: | ---: | ---: | ---: | ---: |
| 5,000 | 0.3752 ms | 0.3739 ms | −0.3% | 20 of 32 |
| 10,000 | 0.6707 ms | 0.6682 ms | −0.4% | 24 of 32 |
| 20,000 | 1.2599 ms | 1.2539 ms | −0.5% | 28 of 32 |

Median CPU time changed by less than 0.5% at every size. The single
20,000-byte append loop took less wall time in 16 of 32 pairs.
Both versions append in place when they can preserve the encoding.
The [0.6.0 to 0.7.0 comparison](results/append-v0.7.0.json)
shows the original change to this loop. See the [Redmine report](results/redmine.md)
for complete Rails requests.

```sh
python3 tools/compare-append.py /path/to/v0.13.0/blood-ruby bin/blood-ruby
```

[Raw timings and executable hashes](results/append.json)

## Compare the runtimes

[Read the four-way report](results/README.md) or
[explore the measurements](https://spacegho.st/blood-ruby#compare).
The sample includes startup, recursion, integer and floating-point loops,
a sieve, collection operations, method dispatch, strings and allocation.
Choose **Run in the playground** to execute any of the ten scripts. Try
[Mandelbrot](https://spacegho.st/blood-ruby?program=floats#play) or
[Fibonacci](https://spacegho.st/blood-ruby?program=fibonacci#play).
The browser checks the original output after one WebAssembly run.
The charts show the native Linux measurements.

### CPU time per run in milliseconds

Each column shows the median of seven fresh processes. Each process ran
the same code ten times and printed ten verified answers. We divided the
total process CPU time by ten, so the first row includes one tenth of
startup. Lower is faster.

| Program | Blood Ruby 0.14 | CRuby 4.1.0 | mruby 4.1.1 | ZRuby a1186b6 |
| --- | ---: | ---: | ---: | ---: |
| [Print 42](bench/startup.rb) | 0.178 | 3.406 | 0.146 | 1.700 |
| [Integer arithmetic](bench/integers.rb) | 30.800 | 23.339 | 27.922 | 10.823 |
| [Mandelbrot](bench/floats.rb) | 11.442 | 24.645 | 27.038 | 75.946 |
| [Fibonacci](bench/fibonacci.rb) | 185.996 | 79.734 | 140.954 | 515.277 |
| [Prime sieve](bench/sieve.rb) | 20.974 | 11.206 | 11.279 | 32.604 |
| [Blocks](bench/blocks.rb) | 10.388 | 19.271 | 51.881 | 53.022 |
| [Objects](bench/objects.rb) | 28.189 | 17.228 | 24.265 | 42.562 |
| [Hashes](bench/hashes.rb) | 47.798 | 23.743 | 34.234 | 50.346 |
| [Word count](bench/words.rb) | 55.318 | 28.507 | 40.043 | 50.924 |
| [Array allocation](bench/allocations.rb) | 28.080 | 16.037 | 19.056 | 50.470 |

[Watch the four-way comparison](https://spacegho.st/blood-ruby/live.html?metric=batch&clock=cpu) or
[inspect all seven pairs against 0.13](https://spacegho.st/blood-ruby?metric=batch&program=floats&clock=cpu#compare).

### Elapsed time and changes since 0.13

[Repeated Mandelbrot](https://spacegho.st/blood-ruby?metric=batch&program=floats#compare)
went from 14.26 to 11.57 ms of wall time per run. [Fibonacci](https://spacegho.st/blood-ruby?metric=batch&program=fibonacci#compare)
went from 224.64 to 187.99 ms. Both used less CPU in all seven pairs.
The integer loop regressed in every pair, from 28.38 to 30.80 ms of CPU
time (+8.5%). The sieve used 3.4% more CPU. The other six programs were
within 2% of their previous CPU times.

The host was shared. One CRuby process took 8.62 seconds on the clock
for ten integer loops while using 0.23 seconds of CPU. All samples
are included. Use the CPU and wall timers together when comparing engines.
In the separate fresh-process measurements, median peak RSS rose on
six of ten programs. [See both timers and memory for each program](results/README.md).

### Reproduce the comparison

The 0.14 comparison uses [CRuby 4.1.0](https://github.com/ruby/ruby/tree/v4_1_0)
without YJIT or ZJIT, [mruby 4.1.1](https://github.com/mruby/mruby/tree/4.1.1)
and [tenderlove's ZRuby from main at a1186b6](https://github.com/tenderlove/zruby/tree/a1186b676635c8019058bab804572c093ac5185d)
in ReleaseFast mode. `make runtimes` builds the pinned versions in
`~/.cache/blood-ruby/runtimes`.
The build script downloads and verifies the sources and
the matching Zig toolchain. See `tools/build-runtimes.sh` for versions.

For these measurements we ran byte-identical copies of the interpreters
from memory-backed storage. CRuby still loaded its standard library from
the pinned installation. Each timed process started fresh after separate
warmup runs. [Executable hashes](results/single.json) identify every build.

For a strict check on one runtime, use
`python3 tools/bootstrap.py --runtime blood-ruby --require-pass blood-ruby`.
Add `--verbose` to locate mismatches by file and line.

Use `make compare` to check program outputs, run the selected CRuby
bootstrap cases, measure ten Ruby programs and write a report in `results/`.
These tools use Bash, Python 3, a C build toolchain, GNU time and the
reference CRuby's Prism parser. The interpreter itself is written in Blood.

To include the previous release, use its [published Linux binary](https://github.com/Spaceghost/blood-ruby/releases/tag/v0.13.0)
as an additional paired measurement. First build the runtimes and run
`make bootstrap` using the same candidate as both timing runs.

```sh
previous=/path/to/v0.13.0/blood-ruby
python3 tools/benchmark.py --previous "$previous" --runs 15 --output results/single.json
python3 tools/benchmark.py --previous "$previous" --repeat 10 --runs 7 --warmup 1 --rss-runs 0 --output results/batch.json
python3 tools/report.py
```

The order of the two Blood Ruby versions reverses each round. Both run
the same scripts and must match the same output. The interactive charts
switch between wall time and CPU time. A large gap between these values
can indicate scheduling delays. Expand the count under the comparison
to see which version ran first and what each one measured in every pair.

[Play the benchmark film](https://spacegho.st/blood-ruby/live.html) to
scrub through all ten programs and save a WebM in supported browsers.
Choose four runtimes or [compare 0.13 with 0.14](https://spacegho.st/blood-ruby/live.html?compare=releases&metric=batch&program=floats).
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
the player. Both bars use completed pairs only. For example, if 0.14 has
finished its third run and 0.13 is still running, both bars show the
median of the first two runs. The count tells you how often 0.14 used
less time or memory. A tie counts as a pair without a win.

The local server binds only to 127.0.0.1 and serves the player and this
run's measurements. Ctrl+C stops it.
Use the regular benchmark command for published results since rendering and
recording can compete for CPU time.

Bootstrap coverage is deliberately narrow. The extractor selects only
top-level literal `assert_equal` pairs from ten CRuby files. A pass on
this set says nothing about the rest of the language or RubyGems.
