# Try one Blood component inside CRuby

`blood-ruby-inflector` exposes the ASCII naming transformations in
[the interpreter](../src/inflector.blood) via a small CRuby extension.
`blood-ruby-activesupport` adds an **opt-in** adapter. Both are source gems
in this repository. Neither installs a different Ruby or changes the global
`ruby` command.

## Use the preview index

With Blood, Clang and CRuby development headers on the build machine, an
existing Rails app can fetch both gems from the project's own index. Keep
the custom source scoped to these gems in the Gemfile.

```ruby
source "https://spacegho.st/blood-ruby/" do
  gem "blood-ruby-inflector", "0.1.0", require: false
  gem "blood-ruby-activesupport", "0.1.0", require: false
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
gem install --local --no-document pkg/components/blood-ruby-inflector-0.1.0.gem
gem install --local --no-document pkg/components/blood-ruby-activesupport-0.1.0.gem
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
cp ../blood-ruby/pkg/components/blood-ruby-{inflector,activesupport}-0.1.0.gem vendor/cache/
```

Add one line to the app's Gemfile.

```ruby
gem "blood-ruby-activesupport", "0.1.0", require: false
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
BloodRuby::ActiveSupport.install!   # both underscore and camelize
BloodRuby::ActiveSupport.disable!   # delegate all calls to ActiveSupport
```

Requiring the adapter alone leaves ActiveSupport's methods untouched.
`install!` prepends one module to the inflector singleton. `disable!` keeps
that module in the ancestor list and dispatches to the original methods.
Restart without the initializer to remove the module entirely. Selection
is process-wide. Set it during boot. Calls with custom acronym rules,
non-ASCII input, String subclasses or unsupported encodings use the
original Rails implementation. The low-level kernel returns `nil` when
it declines an input. The adapter handles fallback.

The interpreter already contains the two kernels. On blood-ruby, run

```sh
bin/blood-ruby -rblood_ruby/inflector -e 'p BloodRuby::Inflector.underscore("XMLParser")'
```

The CRuby bridge does not add CRuby's native extension ABI to the VM.
For the Rails compatibility experiment, keep counts for the two runtime
configurations separate. A passing Redmine test on CRuby with the adapter
enabled measures the adapter. Only a test run by `blood-ruby` measures
the replacement interpreter.
