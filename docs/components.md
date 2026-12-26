# Try one Blood component inside CRuby

`blood-ruby-inflector` exposes the interpreter’s [naming methods](../src/inflector.blood)
and [text filters](../src/text_filters.blood) through a small CRuby extension.
`blood-ruby-activesupport` adds an **opt-in** adapter. Both are source gems
in this repository. Neither installs a different Ruby or changes the global
`ruby` command.

## Use the preview index

With Blood, Clang and CRuby development headers on the build machine, an
existing Rails app can fetch both gems from the project's own index. Keep
the custom source scoped to these gems in the Gemfile.

```ruby
source "https://spacegho.st/blood-ruby/" do
  gem "blood-ruby-inflector", "0.2.0", require: false
  gem "blood-ruby-activesupport", "0.2.0", require: false
end
```

Run `bundle install` and [enable one method](#enable-one-method).
The packages are previews hosted by this project.

## Local install

Install Blood 0.0.23, Clang and the development headers for your CRuby.
For a clean trial, build and install into a temporary gem home.

```sh
tools/build-components.sh
export GEM_HOME="$(mktemp -d)"
export GEM_PATH="$GEM_HOME"
gem install activesupport -v 7.2.4 --no-document
gem install --local --no-document pkg/components/blood-ruby-inflector-0.2.0.gem
gem install --local --no-document pkg/components/blood-ruby-activesupport-0.2.0.gem
ruby tools/test-inflector.rb
```

Use the Ruby you intend to run for both `gem install` commands. A Blood
static library is linked into the extension for that Ruby's ABI. The input
is borrowed while Ruby holds the GVL. Blood writes into a separate output
buffer. Calls do not launch a second interpreter, use a socket or translate
objects through JSON. For CI on another Ruby with the same target, run
`tools/build-components.sh --archive` once and pass
`BLOOD_RUBY_INFLECTOR_LIB="$PWD/pkg/components"` to `gem install` to
reuse the compiled archive. Only use artifacts you built or trust.

## Rails

Start with an app that already has its dependencies installed. From the
app root, copy the two packages built above into the local Bundler cache.

```sh
mkdir -p vendor/cache
cp ../blood-ruby/pkg/components/blood-ruby-{inflector,activesupport}-0.2.0.gem vendor/cache/
```

Add one line to the app's Gemfile.

```ruby
gem "blood-ruby-activesupport", "0.2.0", require: false
```

Run `bundle install --local --no-cache`. Bundler installs the inflector
dependency and compiles the native extension from its packaged source.
A Gemfile `path:` entry skips that build. Use the same packages in each
deployment environment.

## Enable one method

Try a single method in an initializer.

```ruby
require "blood_ruby/active_support"
BloodRuby::ActiveSupport.install!(:underscore)
"Redmine::IssueQuery".underscore    # => "redmine/issue_query"
BloodRuby::ActiveSupport.install!(:blank?, :squish)  # replace the selection
BloodRuby::ActiveSupport.enabled?(:blank?)          # => true
BloodRuby::ActiveSupport.install!                    # all six methods
BloodRuby::ActiveSupport.disable!                    # remove the overrides
```

Requiring the adapter alone leaves ActiveSupport's methods untouched.
Each call to `install!` replaces the process-wide selection. Configure it
during boot. The adapter prepends small modules to the selected owners.
`disable!` removes their methods, restoring the original Rails method owners.
Empty modules remain in the ancestor lists until restart.

| Selected method | Blood handles | Rails handles |
| --- | --- | --- |
| `underscore`, `camelize` | Plain ASCII strings and standard naming rules | Custom acronyms, alternate locale rules and unusual inputs |
| `blank?` | ASCII whitespace in plain strings | Subclasses, including SafeBuffer, and other character sets |
| `squish` | Collapse runs of ASCII whitespace | NULs, strings with instance variables, and all `squish!` calls |
| `strip_heredoc` | Space indentation and line endings, preserving frozen state | Tabs and other encodings |
| `xml_name_escape` | Recognize ordinary safe ASCII names, preserving identity | All escaping and replacement, including invalid names |

No result strings are cached. Changing the English acronym table after boot
takes effect on the next call. The adapter only borrows ordinary UTF-8,
US-ASCII or binary strings. Non-ASCII and unsupported inputs fall back to
Rails. The low-level API returns `nil` for a declined input, including
`BloodRuby::Inflector.xml_name` for a name that needs escaping.

The interpreter contains all six kernels. On blood-ruby, run

```sh
bin/blood-ruby -rblood_ruby/inflector -e 'p BloodRuby::Inflector.underscore("XMLParser")'
```

The CRuby bridge does not add CRuby's native extension ABI to the VM.
For the Rails compatibility experiment, keep counts for the two runtime
configurations separate. A passing Redmine test on CRuby with the adapter
enabled measures the adapter. Only a test run by `blood-ruby` measures
the replacement interpreter.
