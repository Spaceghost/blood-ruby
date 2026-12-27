#!/usr/bin/env bash
# Exercise a real .gem from both runtimes and check dependency resolution
# against local packages. The installer runs with no host ruby on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
exe=${BLOOD_RUBY:-"$PWD/bin/blood-ruby"}
cache=${BLOOD_RUBY_CACHE:-"$HOME/.cache/blood-ruby/runtimes"}
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
export GEM_HOME="$tmp/home" GEM_PATH="$tmp/home"
version=$(sed -n 's/^  VERSION = "\(.*\)"$/\1/p' gem/lib/bloodshot/version.rb)
./tools/build-gem.sh
pkg="$PWD/pkg/bloodshot-$version.gem"
(
    cd "$tmp"
    ruby -rfileutils -rrubygems/package <<'RUBY'
def package(name, version, dir: "lib", file: name, native: false, &block)
  path = "#{dir}/#{file}.rb"
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, "module Offline; VERSION = '#{version}'; end\n")
  Gem::Package.build Gem::Specification.new { |s|
    s.name = name
    s.version = version
    s.required_ruby_version = ">= 3.0"
    s.summary = "Local blood-ruby integration test"
    s.authors = ["Test"]
    s.homepage = "https://example.org/"
    s.license = "MIT"
    s.require_paths = [dir]
    s.files = [path]
    if native
      File.write("extconf.rb", 'File.write("extconf-ran", "bad")')
      s.extensions = ["extconf.rb"]
      s.files << "extconf.rb"
    end
    block&.call(s, path)
  }
end
%w[1.2.1 1.2.11 1.3.0].each { |v| package("support-library", v, dir: "src", file: "api/alias") }
package("with-dep", "1.0") do |s, path|
  File.write(path, "require 'api/alias'\nputs Offline::VERSION\n")
  s.add_runtime_dependency "support-library", "~> 1.2.0", ">= 1.2.1"
  s.add_development_dependency "absent", "~> 9.1"
end
package("compiled", "1.0", native: true)
package("missing-dep", "1.0") { |s| s.add_runtime_dependency "absent", "~> 1.0" }
RUBY
) > "$tmp/build.log"
offline() { PATH="$tmp" "$exe" "$@"; }
reject() {
    if offline gem install --local "$1" >"$tmp/errors" 2>&1; then
        echo "unexpectedly installed $1" >&2
        exit 1
    fi
    grep -Fq "$2" "$tmp/errors" || { cat "$tmp/errors" >&2; exit 1; }
}
offline gem install --local "$pkg"
offline -S gem install --local "$pkg" | grep -q "Already installed"
offline gem list bloodshot | grep -Fx "bloodshot ($version)"
# The wrapper version is independent of the interpreter version.
gem build blood-ruby-inflector.gemspec --output "$tmp/wrapper.gem" > "$tmp/wrapper.log"
offline gem install --local "$tmp/wrapper.gem"
[[ $(offline -rblood_ruby/inflector -e 'puts BloodRuby::Inflector.squish(" red   stone ")') == 'red stone' ]]
offline gem which bloodshot | grep -Fq "/bloodshot-$version/lib/bloodshot.rb"
offline -S bloodshot-rb --demo > "$tmp/native"
offline gem exec bloodshot-rb --demo > "$tmp/exec"
ruby gem/examples/contact.rb > "$tmp/reference"
cmp "$tmp/reference" "$tmp/native"
cmp "$tmp/reference" "$tmp/exec"
offline gem install --local "$tmp/with-dep-1.0.gem"
[[ $(offline -rwith-dep -e '') == 1.2.11 ]]
[[ $(ruby -rwith-dep -e '') == 1.2.11 ]]
# Plugin discovery sees an installed gem's custom require path before
# activation, in addition to any extra directories on the load path.
mkdir -p "$tmp/extra-plugins/api/directory.rb"
echo 'raise "plugin loaded during discovery"' > "$tmp/extra-plugins/api/external.rb"
cat > "$tmp/plugins.rb" <<'RUBY'
require 'rubygems'
extra = File.join(__dir__, "extra-plugins")
$LOAD_PATH.unshift(extra, extra)
key = "support-library"
raise if Gem.loaded_specs.key?(key)
gem_file = File.join(ENV.fetch("GEM_HOME"), "gems", "#{key}-1.2.11", "src/api/alias.rb")
local = File.join(extra, "api/external.rb")
raise unless Gem.find_files("api/*") == [local, gem_file]
raise unless Gem.find_files("api/alias", false) == [gem_file]
raise unless Gem.find_files("api/alias") == [gem_file]
raise if Gem.loaded_specs.key?(key)
require "api/alias"
raise unless Gem.find_files("api/*") == [local, gem_file]
raise unless Gem.loaded_specs.key?(key)
RUBY
offline "$tmp/plugins.rb"
ruby "$tmp/plugins.rb"
reject "$tmp/compiled-1.0.gem" 'native extension'
reject "$tmp/missing-dep-1.0.gem" 'no matching local gem'
[[ ! -d "$GEM_HOME/gems/missing-dep-1.0" && ! -d "$GEM_HOME/gems/compiled-1.0" ]]
head -c 133 "$pkg" > "$tmp/bad.gem"
reject "$tmp/bad.gem" 'tar'
mkdir -p "$tmp/collision/bin"
echo keep > "$tmp/collision/bin/bloodshot-rb"
GEM_HOME="$tmp/collision" reject "$pkg" 'refusing to overwrite'
[[ $(cat "$tmp/collision/bin/bloodshot-rb") == keep ]]
if [[ ${1:-} == --online ]]; then
    export GEM_HOME="$tmp/online" GEM_PATH="$tmp/online"
    "$exe" gem install bloodshot -v "$version"
    "$exe" -S bloodshot-rb --demo > "$tmp/remote"
    cmp "$tmp/reference" "$tmp/remote"
    "$exe" gem install commonmarker -v 2.3.2
    BLOOD_RUBY_COMMONMARKER_LIB= offline -e '
      begin
        require "commonmarker"
        abort "unexpected native Commonmarker adapter"
      rescue LoadError => e
        raise unless e.path == "commonmarker/commonmarker"
      end
    '
    if [[ -n ${BLOOD_RUBY_COMMONMARKER_LIB:-} ]]; then
      offline "$PWD/tools/rails/markdown.rb" > "$tmp/markdown"
      offline -e '
        require "commonmarker"
        doc = Commonmarker.parse("Hello **world**")
        GC.start
        raise unless doc.walk.map(&:type) == [:document, :paragraph, :text, :strong, :text]
        raise unless doc.to_html == "<p>Hello <strong>world</strong></p>\n"
      '
    fi
    "$exe" gem install prism -v 2.3.0
    "$exe" gem install bcrypt -v 3.1.22
    BLOOD_RUBY_PRISM_LIB= BLOOD_RUBY_BCRYPT_LIB= offline -e '
      %w[prism bcrypt].each do |name|
        begin
          require name
          abort "unexpected native adapter for #{name}"
        rescue LoadError => e
          raise unless e.path == (name == "prism" ? "ffi" : "bcrypt_ext")
        end
      end
    '
    if [[ -n ${BLOOD_RUBY_PRISM_LIB:-} ]]; then
      offline -e '
        require "ripper"
        input = "x = 42"
        result = Prism.parse(input)
        GC.start
        raise unless result.success? && result.value.locals == [:x]
        raise unless Ripper.sexp(input)[0] == :program
        raise if require("prism")
        begin
          BloodRuby::Prism.__serialize("short")
          abort "malformed Prism request accepted"
        rescue ArgumentError
        end
      '
    fi
    if [[ -n ${BLOOD_RUBY_BCRYPT_LIB:-} ]]; then
      offline "$PWD/tools/rails/password.rb" > "$tmp/bcrypt"
      offline -e '
        require "bcrypt"
        raise unless BloodRuby::BCrypt.__request("short").nil?
        example = BCrypt::Password.create("test sample", cost: 4)
        GC.start
        raise unless example.is_password?("test sample") && !example.is_password?("other")
      '
    fi
    "$exe" gem install nokogiri -v 1.19.8
    BLOOD_RUBY_NOKOGIRI_LIB= offline -e '
      begin
        require "nokogiri"
        abort "unexpected native Nokogiri adapter"
      rescue LoadError => e
        raise unless e.path == "nokogiri/nokogiri"
      end
    '
    if [[ -n ${BLOOD_RUBY_NOKOGIRI_LIB:-} ]]; then
      for sample in documents fragments reparent; do
        offline "$PWD/tools/rails/$sample.rb" > "$tmp/$sample"
      done
      offline -e '
        require "nokogiri"
        raise if require("nokogiri") || Nokogiri.uses_gumbo?
        raise unless Nokogiri::VERSION == "1.19.8" && Nokogiri::LIBXML_LOADED_VERSION == "21504"
        raise unless Racc::Parser::Racc_Runtime_Type == "ruby"
        element = Nokogiri::XML("<r><a>retained</a></r>").at_css("a")
        GC.start
        raise unless element.content == "retained"
        begin
          Nokogiri::XML("<a/>") { |cfg| cfg.noent }
          abort "unexpected support for entity substitution"
        rescue NotImplementedError
        end
        begin
          Nokogiri::XML(%q{<!DOCTYPE a [<!ENTITY word "hello">]><a>&word;</a>})
          abort "unexpected support for entity declarations"
        rescue Nokogiri::XML::SyntaxError
        end
        begin
          Nokogiri::XML("<a></b>") { |cfg| cfg.strict }
          abort "malformed XML accepted in strict mode"
        rescue Nokogiri::XML::SyntaxError
        end
      '
    fi
    "$exe" gem install sqlite3 -v 2.5.0
    offline "$PWD/tools/rails/sqlite.rb" > "$tmp/sqlite"
    BLOOD_RUBY_SQLITE=0 offline -e '
      begin
        require "sqlite3"
        raise "SQLite bridge unexpectedly enabled"
      rescue LoadError => e
        raise unless e.path == "sqlite3/sqlite3_native"
      end
    '
    (
      # Unreachable databases and partially read statements must release
      # their handles even if the application never calls close.
      ulimit -n 48
      offline -rsqlite3 -e '
        def leave(path, i)
          db = SQLite3::Database.new(path)
          db.execute("CREATE TABLE IF NOT EXISTS t(id INTEGER)")
          stmt = db.prepare("SELECT ?")
          stmt.bind_param(1, i)
          raise unless stmt.step == [i]
          db.close if i.odd?
          nil
        end
        fds = Dir.children("/proc/self/fd").size
        128.times do |i|
          leave(ARGV.first, i)
          GC.start if i % 8 == 0
        end
        GC.start
        raise "SQLite handles leaked" if Dir.children("/proc/self/fd").size > fds
      ' "$tmp/lifetime.db"
    )
    "$exe" gem install bigdecimal -v 4.1.4
    offline -rbigdecimal/util -e '
      raise unless BigDecimal::VERSION == "4.1.4"
      raise unless BigDecimal("5.5").divmod(2).first.instance_of?(Integer)
      raise unless ["19.95", "6.74", "3.30"].sum(&:to_d).to_s("F") == "29.99"
    '
    "$exe" gem install json -v 3.3.2
    "$exe" gem install activesupport -v 8.1.4.1
    offline "$PWD/tools/test-installed-json.rb"
    offline --disable-gems -rjson -e '
      raise if defined?(JSON::Coder)
      raise unless JSON.load("[3,4]") == [3,4]
    '
fi
echo "RubyGems archive, dependency, executable, interoperability and rejection checks passed."
