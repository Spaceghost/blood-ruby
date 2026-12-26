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
abort "unexpected defaults" unless adapter::METHODS.select { |m| adapter.enabled?(m) } == adapter::DEFAULTS
adapter.install!(*adapter::METHODS)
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
        raise "thread mismatch" unless "new_JSON_user_id".titleize == "New Json User"
        raise "thread mismatch" unless "hello world".parameterize == "hello-world"
        raise "thread mismatch" unless "one two 3".truncate_words(2) == "one two..."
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
adapter.install!(*adapter::METHODS)
cases.each_with_index do |(word, name), index|
  result = evaluate(name, word)
  next if result == expected[index]
  abort "#{name}(#{word.inspect}): expected #{expected[index].inspect}, got #{result.inspect}"
end
comparisons += cases.size
adapter.disable!


# Capture primitives before installation. In particular, a bound original
# titleize would still call the current underscore and humanize methods.
def snapshot(result, input)
  return result unless result.is_a?(String)
  ivars = result.instance_variables.sort.map { |name| [name, result.instance_variable_get(name)] }
  [result.b, result.encoding, result.class, result.frozen?, result.equal?(input), ivars]
end

def observe(receiver, callback)
  input = receiver.is_a?(String) && !receiver.frozen? ? receiver.clone : receiver
  begin
    result = snapshot(callback.call(input), input)
  rescue StandardError => e
    result = [e.class, e.message]
  end
  [result, snapshot(input, input)]
end

def compare_group(adapter, inputs, operations)
  expected = operations.map { |_, op| inputs.map { |s| observe(s, op) } }
  adapter.install!(*adapter::METHODS)
  operations.each_with_index do |(name, op), i|
    inputs.each_with_index do |s, j|
      actual = observe(s, op)
      next if actual == expected[i][j]
      abort "#{name}(#{s.inspect[0, 140]}, #{s.encoding}): expected #{expected[i][j].inspect[0, 450]}, got #{actual.inspect[0, 450]}"
    end
  end
  adapter.disable!
  operations.size * inputs.size
end

labels = [
  "_id", " id", "__id", "_ _id", "Id", "user_ID", "_user_id", "a___id", " first_ID",
  "employee_id", "man from the boondocks", "TheManWithoutAPast", "x-men: the last stand",
  "rock'n'roll", "t'es(t)a", "ex)cel(l)ent", "one`day", "john’s_house", "a\0b\0c", "x_1st",
  "   \n_id", "\r\t_1_id", "~\n `ProjectIssue_id", "Foo.bar-id", "a\\\\b", "café déjà vu",
  "issue_id".dup.tap { |s| s.instance_variable_set(:@metadata, 1) },
  "Admin_User_id".dup.tap { |s| s.instance_variable_set(:@metadata, 2) },
  "a_b".dup.tap { |s| def s.to_s = "custom_label_id" },
  "ab c".encode("US-ASCII"), "x\ty z".b, "abc".encode("UTF-16LE"), "foo".dup.force_encoding("GB18030"),
  "foo's\tbar".dup, ActiveSupport::SafeBuffer.new("web_post_id"), Class.new(String).new("custom_thing_id")
]
punctuation = ("ABCabx0123_–-'()" + 96.chr + ".,:!/\r\n\t_ ").chars
1_200.times { labels << Array.new(rng.rand(0..45)) { punctuation.sample(random: rng) }.join }
more = samples.grep(String).first(3000) + words.first(525)
comparisons += compare_group(adapter, labels + more, {
  underscore: ->(s) { original.underscore(s) },
  camelize: ->(s) { original.camelize(s) },
  humanize: ->(s) { original.humanize(s) },
  lower: ->(s) { original.humanize(s, capitalize: false, keep_id_suffix: true) },
  titleize: ->(s) { original.titleize(s) },
  keep_id: ->(s) { original.titleize(s, keep_id_suffix: true) },
  slug: ->(s) { original.parameterize(s) },
  custom_slug: ->(s) { original.parameterize(s, separator: "_", preserve_case: true, locale: :en) },
  empty_separator: ->(s) { original.parameterize(s, separator: "") }
})
comparisons += compare_group(adapter, labels.first(34) + words.first(35), {
  nil_separator: ->(s) { original.parameterize(s, separator: nil) },
  unicode_separator: ->(s) { original.parameterize(s, separator: "∙") },
  multi_separator: ->(s) { original.parameterize(s, separator: ".+") },
  nul_separator: ->(s) { original.parameterize(s, separator: "\0") },
  binary_separator: ->(s) { original.parameterize(s, separator: "-".b) },
  odd_separator: ->(s) { original.parameterize(s, separator: "-".encode("UTF-16LE")) },
  zero: ->(s) { s.truncate_words(0) },
  negative: ->(s) { s.truncate_words(-1) },
  float: ->(s) { s.truncate_words(2.5) },
  huge: ->(s) { s.truncate_words(1 << 68) },
  custom: ->(s) { s.truncate_words(2, separator: /[ _]+/, omission: "#") },
  options: ->(s) { s.truncate_words(1, { separator: "x" }) }
})
words.each_slice(2500) do |chunk|
  comparisons += compare_group(adapter, chunk, {
    squish!: ->(s) { s.squish! },
    one: ->(s) { s.truncate_words(1) },
    two: ->(s) { s.truncate_words(2) },
    four: ->(s) { s.truncate_words(4) }
  })
end

labels_and_rules = {
  class_label: ->(s) { original.titleize(s) },
  attribute: ->(s) { original.humanize(s) }
}
original.inflections(:en) { |rules| rules.acronym("JSON"); rules.human(/_cnt\z/, " count") }
comparisons += compare_group(adapter, %w[json_api_cnt admin_cnt foo_id], labels_and_rules)
utf8 = ["é", "A\u0301BC", "A\u0301BCDE", "👨‍👩‍👧‍👦 Family", "🇯🇵", "🇨🇦\r\n👋", "a𝄞b", "one\r\ntwo",
        "<script>&\u2028\n\u2029 漢字", "x\u00a0y", " x</script> " * 200, "<&>" * 513,
        "\u0000\u2028", " 123 \u3000 test   foo ", "hello".encode("UTF-16BE")]
codes = [0x85, 0xa0, 0x1680, 0x180e, *(0x1fff..0x200f), 0x2027, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff]
codes.each do |cp|
  c = cp.chr(Encoding::UTF_8)
  utf8.concat([c, " \t#{c} ", "#{c}🚄#{c}Été#{c}", c.b])
end
alpha = ["&", "<", ">", "é", "\r", "\n", "日", "👩🏽‍💻", "\u0301", "\0", "ruby", " ", "\t", "\u0085", "\u2028", "\u2029", "\u3000"]
500.times { utf8 << Array.new(rng.rand(1..64)) { alpha.sample(random: rng) }.join }
utf8.concat(words.first(100))
comparisons += compare_group(adapter, utf8, {
  spaces: ->(s) { s.blank? },
  squish: ->(s) { s.squish },
  squish!: ->(s) { s.squish! },
  escape: ->(s) { ERB::Util.json_escape(s) },
  words: ->(s) { s.truncate_words(2) },
  bytes: ->(s) { s.truncate_bytes(7) },
  too_small: ->(s) { s.truncate_bytes(2) },
  exact: ->(s) { s.truncate_bytes(3) },
  room: ->(s) { s.truncate_bytes(20) },
  truncated: ->(s) { s.truncate_bytes(6, omission: nil) },
  omitted: ->(s) { s.truncate_bytes(7, omission: "[]") },
  nil_options: ->(s) { s.truncate_words(2, nil) },
  empty_options: ->(s) { s.truncate_words(2, {}) }
})
adapter.install!
original.inflections(:en) { |rules| rules.clear(:acronyms) }
abort "human rule missed" unless original.humanize("issue_cnt") == "Issue count"
original.inflections(:en) { |rules| rules.clear(:humans) }
abort "stale custom rule" unless original.humanize("issue_cnt") == "Issue cnt"
adapter.install!(:titleize, :squish!)
abort "unexpected selection" unless adapter.enabled?(:squish!) && !adapter.enabled?(:squish) &&
  adapter.enabled?(:titleize) && !adapter.enabled?(:humanize)
abort "fused label" unless original.titleize("order_id") == "Order"
adapter.disable!
puts "#{comparisons} ActiveSupport comparisons passed, plus opt-in, custom rules, GC and thread checks"
