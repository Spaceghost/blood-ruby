# frozen_string_literal: true

# Compare to the unmodified ActiveSupport loaded by this specific Ruby.
require "active_support/inflector"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/filters"
require "active_support/core_ext/string/strip"
require "active_support/core_ext/string/output_safety"
require "active_support/core_ext/erb/util"
original = ActiveSupport::Inflector
filters = [:blank?, :squish, :strip_heredoc].to_h { |name| [name, String.instance_method(name)] }
escape = ERB::Util.method(:xml_name_escape)
underscore = original.method(:underscore)
camelize = original.method(:camelize)
require "blood_ruby/active_support"

adapter = BloodRuby::ActiveSupport
abort "changed methods during require" unless original.method(:underscore) == underscore
abort "changed String during require" unless filters.all? { |name, method| String.instance_method(name) == method }
adapter.install!(:underscore)
abort "selective install changed XML" unless ERB::Util.method(:xml_name_escape) == escape
abort "selective install changed String" unless filters.all? { |name, method| String.instance_method(name) == method }
abort "unexpected selection" unless adapter.underscore? && !adapter.camelize?
adapter.install!
adapter.install!
abort "installed twice" unless original.singleton_class.ancestors.count(adapter::FastMethods) == 1
begin
  adapter.install!(:typo)
  abort "unknown feature accepted"
rescue ArgumentError
  # Expected.
end

def check(expected, actual, original)
  unless actual == expected && actual.encoding == expected.encoding &&
      actual.class == expected.class && actual.frozen? == expected.frozen? &&
      actual.equal?(original) == expected.equal?(original)
    abort "mismatch #{original.inspect}: expected #{expected.inspect} (#{expected.encoding}), " \
          "got #{actual.inspect} (#{actual.encoding})"
  end
end

samples = [
  "", "_", "/", "-", "Author", "Redmine::Plugin::IssueHook", "SSLError", "JSONAPI",
  "HTML5Parser", "a:BC", "::_HTTP::::", "user_id", "a/Baz_ABC", "no\u0000Nul",
  "\r\nabc/word", "ßdéjàVu", "なまえ", "a" * 240 + "Object", "X/_" * 4096,
  Class.new(String).new("WebService"), :OrderItem, ActiveSupport::SafeBuffer.new("SafeHTTP"),
  "us_ABC".encode("US-ASCII"), "object".dup.tap { |s| def s.to_s = "WebService" }
]
if (root = ARGV.first)
  Dir.chdir(root) do
    Dir["{app,lib}/**/*.rb"].sort.each do |path|
      samples << path.delete_suffix(".rb")
      samples.concat(File.read(path).scan(/\b[A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*/))
    end
  end
end
rng = Random.new(93_486)
chars = "ABXZabcz0129!:/.@_- \n".chars
10_000.times { samples << Array.new(rng.rand(0..70)) { chars.sample(random: rng) }.join }
samples.uniq!
samples.concat(samples.grep(String).select(&:ascii_only?).first(100).map(&:b))
comparisons = 0
samples.each do |input|
  input.freeze
  check(underscore.call(input), original.underscore(input), input)
  [true, false, :lower, :upper, nil].each do |upper|
    check(camelize.call(input, upper), original.camelize(input, upper), input)
  end
  comparisons += 6
end

# Late changes to Rails inflection rules, disabled methods, GC and new
# native threads must all retain ActiveSupport semantics.
def stress
  Array.new(4) do
    Thread.new do
      1000.times do
        raise "thread mismatch" unless "HTTPSConnection".underscore == "https_connection"
        raise "thread mismatch" unless "rack/middleware".camelize == "Rack::Middleware"
        raise "thread mismatch" unless "  ".blank? && " Hello\nWorld ".squish == "Hello World"
        raise "thread mismatch" unless ERB::Util.xml_name_escape(:"data-testid") == "data-testid"
      end
    end
  end.each(&:value)
end
stress
GC.compact if GC.respond_to?(:compact)
stress
original.inflections(:en) { |rules| rules.acronym("API") }
abort "acronym ignored" unless "api_client".camelize == "APIClient"
abort "acronym boundary" unless original.underscore("APIClient") == underscore.call("APIClient")
original.inflections(:en) { |rules| rules.clear(:acronyms) }
abort "stale acronym" unless "api_client".camelize == camelize.call("api_client")
original.inflections(:custom) { |rules| rules.acronym("HTTP") }
Thread.new do
  Thread.current[:i18n_fallbacks] = { en: [:custom, :en] }
  raise "fallback ignored" unless "http_request".camelize == camelize.call("http_request")
  raise "fallback ignored" unless original.underscore("HTTPServer") == underscore.call("HTTPServer")
end.value

adapter.disable!
abort "disable failed" if adapter.underscore? || adapter.camelize?
abort "disable did not restore original methods" unless
  original.method(:underscore) == underscore && original.method(:camelize) == camelize &&
  ERB::Util.method(:xml_name_escape) == escape && filters.all? { |name, meth| String.instance_method(name) == meth }

def evaluate(name, input)
  result = name == :xml_name_escape ? ERB::Util.xml_name_escape(input) : input.public_send(name)
  return result unless result.is_a?(String)
  [result.b, result.encoding, result.class, result.frozen?, result.equal?(input), result.instance_variables]
rescue ArgumentError, EncodingError => e
  [e.class, e.message]
end

space = "\t\n\r \v\f\u0000"
words = [
  "", "    ", " \r\n ", "  \r\n \n   foo\n  bar\n    ", "   foo\n \t bar", "\u00a0", "　",
  "  web site  ".encode("UTF-16LE"), "x\xff", "\xff", "a".b << "\xff".b, "\x80".b.force_encoding("US-ASCII"),
  "   aaa  ".dup.tap { |s| s.instance_variable_set(:@tag, 123) }, ActiveSupport::SafeBuffer.new("<&>"),
  Class.new(String).new("  foo\n"), "safe".dup.tap { |s| def s.blank? = true },
  " a   b " * 400, "   foo\r\n     bar\n" * 512, "x" * 268, "_", "a:b", "a_-1", "0a", "@tag"
]
128.times do |i|
  words << i.chr << "x#{i.chr}" << " #{i.chr}\n  y\n"
end
letters = ("abXY12&@:.\n  " + space).chars
6_000.times do
  words << Array.new(rng.rand(1..90)) { letters.sample(random: rng) }.join
  words << Array.new(rng.rand(1..9)) { (" " * rng.rand(0..10)) + ["x", "x y", "", "\r"].sample(random: rng) }.join("\n")
end
words.concat(words.select(&:ascii_only?).first(100).map(&:b))
words.each_with_index { |word, index| word.freeze if index.odd? }
cases = words.product(filters.keys + [:xml_name_escape])
cases.concat([:name, :"data-value", :"x&y", :élève, :""].product([:xml_name_escape]))
expected = cases.map { |word, name| evaluate(name, word) }
adapter.install!(:blank?)
abort "blank-only install" unless adapter.enabled?(:blank?) && !adapter.camelize? &&
  !adapter.enabled?(:squish) && ERB::Util.method(:xml_name_escape) == escape
adapter.install!
cases.each_with_index do |(word, name), index|
  result = evaluate(name, word)
  next if result == expected[index]
  abort "#{name}(#{word.inspect}): expected #{expected[index].inspect}, got #{result.inspect}"
end
comparisons += cases.size
adapter.disable!
puts "#{comparisons} ActiveSupport comparisons passed, plus opt-in, acronym, GC and thread checks"
