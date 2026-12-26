# frozen_string_literal: true

# Compare to the unmodified ActiveSupport loaded by this specific Ruby.
require "active_support/inflector"
original = ActiveSupport::Inflector
underscore = original.method(:underscore)
camelize = original.method(:camelize)
require "blood_ruby/active_support"

adapter = BloodRuby::ActiveSupport
abort "changed methods during require" unless original.method(:underscore) == underscore
adapter.install!(:underscore)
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
  Class.new(String).new("WebService"), :OrderItem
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
adapter.disable!
abort "disable failed" if adapter.underscore? || adapter.camelize?
puts "#{comparisons} ActiveSupport comparisons passed, plus opt-in, acronym, GC and thread checks"
