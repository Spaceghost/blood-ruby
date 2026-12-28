# Run Blood methods inside an existing Rails app

The [inflector](../src/inflector.blood) and [text filters](../src/text_filters.blood)
ship as `blood-ruby-inflector`. A second gem, `blood-ruby-activesupport`,
connects those functions to Rails. Calls run in the current process. There is
no background service, replacement `ruby` command or cache of previous answers.

[Method measurements](../results/components.md) · [Redmine application test](../results/redmine.md)

## Install

These are preview gems distributed through the project's own index. For
ActiveSupport 7.2 through 8.1, add this block to your existing Gemfile.
Keep the default source for Rails and the rest of your dependencies.

```ruby
source "https://spacegho.st/blood-ruby/" do
  gem "blood-ruby-inflector", "0.14.0", require: false
  gem "blood-ruby-activesupport", "0.14.0"
end
```

Run `bundle install`. Rails' normal `Bundler.require` loads the recommended
selection. For an existing script using Bundler, require the gem by name.

```ruby
require "blood-ruby-activesupport"

"Admin::IssueQuery".underscore                 # => "admin/issue_query"
"new_issue_id".humanize                        # => "New issue"
"  ready　for   review  ".squish                # => "ready for review"
BloodRuby::ActiveSupport.enabled?(:titleize)    # => true
```

## Try it in Blood Ruby

Download the [standalone 0.14 Linux CLI](https://spacegho.st/blood-ruby/files/blood-ruby-linux-x64.tar.gz)
and open the extracted directory. This example uses a temporary gem home.
The first install fetches ActiveSupport and its dependencies from RubyGems.
The second fetches both preview gems from the project index.

```sh
(
  set -e
  home=$(mktemp -d)
  export GEM_HOME="$home"
  export GEM_PATH="$home"
  ./blood-ruby gem install \
    activesupport -v 8.1.4.1
  ./blood-ruby gem install \
    blood-ruby-activesupport -v 0.14.0 \
    --source https://spacegho.st/blood-ruby/
  ./blood-ruby -rblood-ruby-activesupport -e '
    title = "Closed issue on a closed version"
    puts title.parameterize
    puts title.truncate_words(3)
    puts "assigned_to_id".humanize
    puts "custom_field_enumeration".camelize.titleize
  '
)
```

The output matches [example 11](https://spacegho.st/blood-ruby?engine=ruby&workload=issue_card&card=11#activesupport).

```text
closed-issue-on-a-closed-version
Closed issue on...
Assigned to
Custom Field Enumeration
```

The same steps work with ActiveSupport 7.2.4 and 8.0.5.2. With 8.1.4.1,
the installer also resolves `json` 3.3.2. Blood parses the input and the
gem supplies its Ruby generator. Concurrent Ruby warns that it uses a
synchronized map on this engine.

## Which methods run in Blood?
| Tested runtime on x86-64 Linux | How it loads | Recommended selection |
| --- | --- | --- |
| CRuby 3.1 through 3.4, 4.0 and 4.1 | The GNU/Linux gem selects a bundled extension for the local Ruby ABI. | 33 methods on 3.2+, 32 on 3.1, plus the guarded Psych 5.2.2 optimization |
| JRuby 10.1 | The Java gem uses JRuby's bundled FFI and a private Linux library. | 19 methods covering interpolation, transliteration, naming, whitespace, indentation, truncation, XML and byte repair |
| TruffleRuby Community 40.1 | The source gem builds a Blood shared library and uses TruffleRuby's FFI. | `pluralize`, `singularize`, `underscore`, `humanize`, `titleize`, `transliterate`, `interpolate_hash`, `squish`, `squish!`, `indent`, `indent!`, `strip_heredoc`, `truncate_words`, `truncate_bytes`, `tidy_bytes`, `xml_name_escape` and `to_query` |
| Blood Ruby 0.14.0 | The CLI loads its built-in inflector and the Ruby adapter from the gems. | 28 methods, with the three ERB helpers available on request |

The prebuilt packages target x86-64 Linux with glibc 2.31 or newer.
On that target CRuby and JRuby can use the prebuilt gems without installing
Blood. A forced source install, an older resolver that picks the source gem,
or TruffleRuby requires [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25),
Clang and make. CRuby source builds also need Ruby development headers.
On a different platform, build from source with a supported Blood toolchain
and test locally. The Java package requires a compatible `libbru` on other
hosts. Platforms outside the table have not been verified.

Use component gems 0.4.0 with Blood Ruby 0.4 and 0.5, and 0.5.0 with
Blood Ruby 0.6. Use 0.6.0 with Blood Ruby 0.7. The 0.7.0 gems use the
truncation helpers in Blood Ruby 0.8. Use 0.8.0 with Blood Ruby 0.9 for
Unicode XML names. The 0.9.0 gems use the nested key helpers in Blood Ruby
0.10.0. For the 0.10.0 and 0.11.0 adapters use Blood Ruby 0.11.0. Its
built-in extension supports shallow keys, deep copies, queries and transliteration.
Use 0.12.0 with Blood Ruby 0.12 for I18n interpolation. The 0.13.0 pair
adds faster transliteration of ASCII and Latin text. The 0.14.0 pair keeps
those methods and defaults for Blood Ruby 0.14. The HTML attribute
renderer needs the CRuby extension and loads when Action View is available.

On JRuby, the default selection adds `blank?`, `camelize` and
`parameterize` to the TruffleRuby list and leaves `to_query` with Rails.
JRuby's built-in CGI extension is faster for short fields after warmup.
TruffleRuby uses Ruby code for escaping. Its default adapter combines
escaping and joining each ordinary key and value in Blood. Rails keeps
control of ordering, containers and custom serializers on both JVMs.
A custom `CGI.escape` takes precedence, even if installed later. Use
`BloodRuby::ActiveSupport::DEFAULTS` to inspect the local selection.
Runtime-specific defaults reflect the measured cost of crossing the FFI
boundary. Test with your own data before changing them. The
[Redmine fixtures](../results/components.md) separate plain ASCII, valid
Unicode, malformed bytes and forced conversion. Both JVMs handle ordinary
ASCII before crossing the FFI boundary. Nested key conversion remains
opt-in on the JVMs.

[Follow one issue through the five calls](https://spacegho.st/blood-ruby?engine=ruby&workload=issue_card&card=11#activesupport).
The examples pair titles and fields from Redmine's `test/fixtures/issues.yml`
with model names from `app/models` in the same order as the benchmark.
To regenerate [the examples](../results/issue-cards.json), run
`ruby tools/issue-cards.rb "$HOME/.cache/blood-ruby/redmine-6.1.7"`
with the measured ActiveSupport version. The command checks the input
and output hashes for each engine before printing the JSON.

## Enable one method

For a smaller change, set `require: false` on **both** Gemfile entries and
put the following in an initializer. Loading this path alone leaves Rails'
method owners unchanged.

```ruby
require "blood_ruby/active_support"
BloodRuby::ActiveSupport.install!(:titleize)
```

Each call replaces the selection for the entire process. Configure the
selection at boot. Avoid changing it while other threads serve requests.

```ruby
adapter = BloodRuby::ActiveSupport
adapter.install!(:underscore, :squish)    # two methods
adapter.install!                          # defaults for this runtime
adapter.install!(*adapter::METHODS)        # include every supported method
adapter.disable!                          # restore the original method owners
```

Disabling removes the methods from the prepended modules. Empty modules
remain in the ancestor lists. Some short operations cost more through FFI
than the original Ruby code. Use the [benchmark harness](#measure-your-runtime)
to make a selection for your app.

## What goes through Blood

The adapter delegates an unsupported call to the next Ruby implementation
with its arguments intact. An ordinary string result is a fresh value unless
the Rails contract requires identity. String subclasses, including
`ActiveSupport::SafeBuffer`, retain their own behavior.

| Method | Blood handles | Examples that go to Rails |
| --- | --- | --- |
| `pluralize`, `singularize` | ASCII words with Rails’ default English rules | Other locales, customized rules and live uncountables |
| `dasherize` | Replace underscores with dashes | String subclasses |
| `underscore`, `camelize` | ASCII identifiers, module names and slash paths | Custom acronyms, alternate locale rules, non-ASCII text |
| `humanize`, `titleize` | Default English labels, capitalization and `keep_id_suffix` | Custom human rules, acronyms and non-ASCII text |
| `transliterate` | Normalize common Latin text and apply the live I18n hash in one pass | Complex normalization, custom backends and Proc rules, non-UTF-8 inputs |
| `I18n.interpolate_hash` | Scan named substitutions such as `%{author}` and literal `%%` escapes together | On JRuby and TruffleRuby, messages under 96 bytes or with fewer than ten percent signs stay with I18n. Custom patterns, formatted numbers and unsupported values |
| `ActionView::Helpers::TagHelper::TagBuilder#tag_options` | Render plain attributes on CRuby when the output needs no escaping | Custom renderers, escaped values and explicit `escape: false` |
| `parameterize` | ASCII text and transliterated UTF-8 with `-`, `_` or no separator, with or without case folding | Custom separators, binary strings |
| `blank?` | ASCII and Unicode whitespace | Invalid encodings and custom `empty?` implementations |
| `ActiveSupport::Multibyte::Unicode.tidy_bytes` | Preserve valid UTF-8, repair stray Windows-1252 bytes and honor forced conversion | Unsupported encodings and String subclasses |
| `squish`, `squish!` | Collapse whitespace, including Unicode spaces. The bang form returns the receiver. | NULs and mutation of frozen strings |
| `indent`, `indent!` | UTF-8 lines with inferred indentation or a space or tab, including the empty-line option | Other prefix strings, unusual widths, frozen mutation |
| `strip_heredoc` | Space and tab prefixes, with line endings and frozen state preserved | Unsupported encodings |
| `remove`, `remove!` | One literal string pattern | Regular expressions, multiple patterns, frozen mutation |
| `truncate` | Character counts, custom omission strings and literal separators | Regular expressions, custom options and unsupported lengths |
| `truncate_words` | Whitespace and nonempty literal separators, including repeated delimiters, leading whitespace and custom omission strings | Regular expression separators, unusual counts and custom option objects |
| `truncate_bytes` | Grapheme-aware cuts with a UTF-8 suffix or `nil`, including combining marks and emoji | Scripts with differing grapheme rules and budgets smaller than the suffix |
| `xml_name_escape` | Retain safe names and replace disallowed characters by XML position, including UTF-8 input | Unsupported encodings and custom objects |
| `unwrapped_html_escape` | Return an unchanged, plain ASCII string on CRuby 3.2+ | HTML metacharacters, non-ASCII input, subclasses and other runtimes |
| `html_escape_once` | Escape plain HTML text and preserve existing entities in a SafeBuffer | Subclasses and unsupported encodings |
| `json_escape` | The five Rails JSON substitutions on plain strings | Unsafe encodings, string subclasses and non-strings |
| `Hash#stringify_keys`, `Hash#symbolize_keys` | Convert ordinary string and symbol keys and preserve collision order | Subclasses and keys with custom conversions |
| `Hash#deep_dup` | Copy ordinary nested containers and duplicate mutable leaves | Custom containers and unsupported copy semantics |
| `to_query` | Generate nested Rails queries with the usual escaping and key order | Custom serializers and unsupported objects |
| `Hash#deep_stringify_keys`, `Hash#deep_symbolize_keys` | Copy nested hashes and arrays with ordinary string or symbol keys | Subclasses, custom conversions, unsupported keys, cycles and containers nested 48 levels deep |
| `yaml` | Reuse the loaded StringIO implementation when emitting a Psych 5.2.2 stream on CRuby | Other Psych versions, custom stream writers and subclasses |

Rails' `tableize`, `classify`, `present?`, `presence` and `html_escape` call
the accelerated primitives and retain their own method bodies. Rails still
controls which strings are HTML-safe. ERB on CRuby 3.1 copies unescaped
input, so the adapter leaves `unwrapped_html_escape` alone on that version.
When the adapter is installed it compares a
snapshot of the English rule lists against the [Rails defaults](../src/english.blood).
Each call checks that the live rules still match, including replacement
strings edited in place, and consults the current uncountable set.
Changes take effect on the next call.

Transliteration leaves locale selection, byte repair and custom rules with Rails
and I18n. A [Blood routine](../src/transliteration.blood) handles a verified
subset of NFC and batches replacements from the current I18n table. A
decomposed `"Cafe\u0301"` and `"Café"` produce the same slug. Custom rules
can change between calls. The adapter calls a custom transliterator only
once per slug. On JRuby and TruffleRuby it leaves non-ASCII inputs shorter
than 192 bytes with Rails to avoid the FFI call for small values.

The nested key methods build new containers and share scalar leaves.
CRuby walks Ruby objects through the C extension, Blood Ruby uses its
own heap, and the optional JVM paths use Ruby objects directly. A mapping
that normalizes two keys to the same name keeps the later value. The bang
methods stay with Rails.

The `yaml` selection leaves Psych in charge of the tree, permission checks,
tags and final emission. It skips a repeated `require "stringio"` inside
the stream writer on the affected version. The [Rails harness](../tools/rails/README.md)
measures that change by itself as well as with the other methods.

CRuby keeps the GVL while Blood borrows the input and writes into a disjoint
buffer. The FFI backends use a private input snapshot for concurrent writers.
A direct `BloodRuby::Inflector` call can return `nil` to request fallback.
Use the adapter when you want the complete Rails behavior.

## Build and verify locally

The local source build is useful for trying changes without a registry.

```sh
tools/build-components.sh
export GEM_HOME="$(mktemp -d)"
export GEM_PATH="$GEM_HOME"
gem install activesupport -v 7.2.4 --no-document
gem install --local --no-document pkg/components/blood-ruby-inflector-0.14.0.gem
gem install --local --no-document pkg/components/blood-ruby-activesupport-0.14.0.gem
ruby tools/check-components.rb
ruby tools/test-inflector.rb
ruby tools/test-deep-keys.rb
ruby tools/test-deep-dup.rb
ruby tools/test-query.rb
ruby tools/test-transliteration.rb
ruby tools/test-yaml-emitter.rb
bin/blood-ruby tools/check-components.rb
```

[The upstream Rails test runner](../tools/rails/README.md#test-the-adapter-against-upstream-rails)
also runs ten Rails test files on 7.2.4, 8.0.5.2 and 8.1.4.1. On CRuby
4.1.0, all 2,818 tests and 11,170 assertions passed in each configuration
with zero skips. On each Rails version, JRuby had six failures and two
errors, and TruffleRuby had five failures. Stock and adapted runs reported
the same affected tests on each engine.

The direct API check runs on all four interpreters. In the isolated
Redmine bundle the 0.14.0 packages passed 404,634 inflector comparisons,
2,132 key conversions, 1,040 query comparisons and 813 YAML comparisons.
The [interpolation check](../tools/test-interpolation.rb) matched 1,269
I18n examples in four activation states. The [Action View check](../tools/test-action-view.rb)
matched 5,112 attribute cases in three activation states. Both tests
exercise the fallback to the installed Ruby implementation.
The [transliteration test](../tools/test-transliteration.rb) compared 69,812
inputs to the host implementation. It checked another 932 Rails and I18n
cases across four installation states, including custom rules, invalid
bytes and changing replacement strings. Supplying a Redmine source
directory to the inflector test adds real identifiers to the generated cases.

On CRuby 4.1 run `ruby tools/check-xml-names.rb` with each Rails version.
This compares all 1,112,064 Unicode scalar values at the start and inside
an XML name. Across the three versions all 6,672,384 comparisons matched,
including encoding, identity and frozen state.

For a local Bundler installation, put the two gems in `vendor/cache` and
use `bundle install --local`. A Gemfile `path:` dependency skips compilation.

`tools/build-components.sh --archive` also writes `bru.h` and `libbru.a`.
To use the same Blood build for another CRuby ABI on the same target,
set `BLOOD_RUBY_INFLECTOR_LIB` to that directory during `gem install`.
For FFI this variable points to a directory containing a trusted `libbru.so`
or the equivalent shared library on the current platform.

`tools/build-components.sh --platforms` builds the release packages on
Linux x86-64 with CRuby 4.1 development headers, Podman, a C compiler and
Zig. [The release builder](../tools/package-components.rb) uses pinned
Ruby images for the other ABIs. Blood compiles the shared algorithms
with LLVM. Zig links the release libraries against the older glibc target.

## Measure your runtime

Use `tools/rails/redmine setup` to prepare the isolated fixture tree. Install
ActiveSupport 8.1.4.1 and the packaged gems into each runtime's own gem home.
Run the next command in each environment, changing the output file and Ruby
command. Use CPU IDs available on your machine.

```sh
app="$HOME/.cache/blood-ruby/redmine-6.1.7"
python3 tools/compare-components.py run "$app" /tmp/cruby.json --ruby ruby --cpus 1-3
python3 tools/compare-components.py run "$app" /tmp/jruby.json --ruby jruby --cpus 1-3 --warmup 100000
python3 tools/compare-components.py run "$app" /tmp/truffle.json --ruby truffleruby --cpus 1-3 --warmup 100000
python3 tools/compare-components.py report /tmp/cruby.json /tmp/jruby.json /tmp/truffle.json
```

The runner alternates the stock and adapter processes, checks SHA-256
digests of inputs and outputs, and verifies each installed file against the
contents of the corresponding gem in `pkg/components`. It uses the runtime defaults unless invoked
with `--all`. The report command verifies package checksums against
`pkg/components` and writes `results/components.json` and `results/components.md`.
For actual application requests use [the separate Rails harness](../tools/rails/README.md).
