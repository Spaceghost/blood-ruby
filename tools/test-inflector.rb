# frozen_string_literal: true

# Compare to the unmodified ActiveSupport loaded by this specific Ruby.
require "active_support/inflector"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/filters"
require "active_support/core_ext/string/strip"
require "active_support/core_ext/string/indent"
require "active_support/core_ext/string/output_safety"
require "active_support/core_ext/erb/util"
original = ActiveSupport::Inflector
filters = [:blank?, :squish, :strip_heredoc, :indent, :indent!].to_h { |name| [name, String.instance_method(name)] }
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
  "nonempty".dup.tap { |s| def s.empty? = true },
  Class.new(String) { def empty? = true }.new("contains text"),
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
names = [0x40, 0xb7, 0xc0, 0xd7, 0xf7, 0x2ff, 0x300, 0x36f, 0x37e, 0x1fff, 0x200c, 0x203f, 0x2041,
         0x2070, 0x218f, 0x2fef, 0x3000, 0x3001, 0xd7ff, 0xe000, 0xfdcf, 0xfffd, 0xfffe, 0x10000, 0xeffff,
         0xf0000, 0x10ffff].flat_map do |point|
  char = point.chr(Encoding::UTF_8)
  [char, char + "name", "x" + char, (char + " <x>") * 96]
end
names.concat(["4 a!".b, "123-".encode("US-ASCII"), "9".freeze, "雪雪".freeze, ("α" * 256 + "×")])
cases.concat(names.product([:xml_name_escape]))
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
  [result.b, result.encoding, result.class, result.frozen?, result.equal?(input), result.html_safe?, ivars]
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

nouns = %w[
  quiz quizzes ox oxen oxendriver matrix matrices index indices vertex vertices
  mouse mice louse lice box boxes branch branches class classes dish dishes
  university universities day days quay key hive hives shelf shelves wolf wolves
  knife knives safe saves leaf leaves rose roses knife cafes wives halves
  analysis analyses diagnosis diagnoses parenthesis parentheses thesis theses
  synthesis synopses basis bases prognosis prognoses synopsis crisis crises
  tomato tomatoes buffalo buffaloes shoe shoes bus buses alias aliases status
  statuses virus viri octopus octopi axis axes testis testes datum data medium
  media database databases movie movies perspective perspectives news
  zombie zombies move moves sex sexes child children man men person people
  equipment information rice money species series fish sheep jeans police
  quies queries sky skies y f fe ff if offe ium um s S
]
nouns = nouns.flat_map { |word| [word, word.upcase, word.capitalize, "SQL::#{word}", "custom_#{word}",
                                 "a #{word}", "b#{word.upcase}", "x-#{word}", "#{word}\n"] }
nouns.concat(labels).concat(more)
nouns << "fish".dup.tap { |s| def s.to_s = "custom_rule" }
nouns << "".dup.tap { |s| def s.to_s = "empty_input" }
nouns.each_slice(1024) do |chunk|
  comparisons += compare_group(adapter, chunk, {
    pluralize: ->(s) { original.pluralize(s) },
    singularize: ->(s) { original.singularize(s) },
    classify: ->(s) { original.classify(s) },
    tableize: ->(s) { original.tableize(s) }
  })
end

# Exercise the real SafeBuffer subclass, along with a late override of
# the empty? call made by Rails. None of these checks may change safety.
safe = ["", " ", "\u00A0", "x", "\xff", "a".encode("UTF-16LE")].map { |s| ActiveSupport::SafeBuffer.new(s) }
safe.concat(safe.map { |s| copy = s.dup; copy.gsub!(/\A/, "") if copy.ascii_only?; copy.freeze })
comparisons += compare_group(adapter, safe, {
  blank: ->(s) { s.blank? }, present: ->(s) { s.present? }, presence: ->(s) { s.presence }
})
adapter.install!(:blank?)
derived = Class.new(String)
word = derived.new("definitely not empty")
abort "unexpected blank value" if word.blank?
derived.class_eval { def empty? = true }
abort "ignored subclass override" unless word.blank?
def word.empty? = false
abort "ignored singleton override" if word.blank?
adapter.disable!

# Alter the rule table *after* installation. Replacement text may be
# edited in place without changing the identity or length of the array.
adapter.install!(:pluralize, :singularize)
inflections = original.inflections
old = inflections.plurals.last[1]
begin
  inflections.plurals.last[1] = "q"
  abort "in-place replacement ignored" unless "cat".pluralize == "catq"
ensure
  inflections.plurals.last[1] = old
end
pair = inflections.plurals.find { |_, replacement| !replacement.frozen? }
if pair
  old = pair[1].dup
  begin
    pair[1].replace("custom")
    check(original.method(:pluralize).super_method.call("zombies"), "zombies".pluralize, "zombies")
  ensure
    pair[1].replace(old)
  end
end
if RUBY_ENGINE == "ruby" && inflections.uncountables.instance_variable_defined?(:@regex_array)
  set = inflections.uncountables
  patterns = set.instance_variable_get(:@regex_array)
  prior = patterns.first
  begin
    patterns[0] = /\bcircuit\Z/i
    abort "missed in-place uncountable edit" unless original.pluralize("circuit") == "circuit"
    abort "kept stale pattern" unless original.pluralize("equipment") == "equipments"
  ensure
    patterns[0] = prior
  end
  begin
    def set.uncountable?(s) = s == "circuit" || super
    abort "missed custom uncountable predicate" unless original.pluralize("circuit") == "circuit"
  ensure
    set.singleton_class.remove_method(:uncountable?)
  end
end
inflections.uncountable("organ")
abort "custom uncountable ignored" unless "organ".pluralize == "organ"
inflections.uncountables.delete("fish")
abort "removed uncountable" unless "fish".pluralize == "fishes"
inflections.uncountable("fish")
inflections.uncountables.delete("organ")
original.inflections(:other) { |rules| rules.irregular("day", "tag") }
abort "non-English rules missed" unless original.pluralize("day", :other) == "tag"
adapter.disable!

# Test literal matching independently of regexp matching, including receiver
# identity, metadata on dup, invalid input and multi-pattern order.
inputs = labels + words.first(800) + [
  "aaaaa", "a.a.a", "x".freeze, "  \u0000\n x \n", "🌊a🎆.\u0301.🎆",
  "abc\xFF".b.force_encoding(Encoding::UTF_8), "f".b * 8192,
  "x".dup.tap { |s| s.instance_variable_set(:@origin, :ticket) }
]
comparisons += compare_group(adapter, inputs, {
  dasherize: ->(s) { original.dasherize(s) },
  truncate: ->(s) { s.truncate(6) },
  truncate_small: ->(s) { s.truncate(2) },
  truncate_exact: ->(s) { s.truncate(3) },
  truncate_separator: ->(s) { s.truncate(8, separator: " ") },
  truncate_omission: ->(s) { s.truncate(5, omission: "…") },
  truncate_unicode: ->(s) { s.truncate(6, omission: "☃", separator: "·") },
  truncate_regexp: ->(s) { s.truncate(8, omission: "--", separator: /[. ]+/) },
  truncate_empty: ->(s) { s.truncate(3, omission: "", separator: "") },
  truncate_negative: ->(s) { s.truncate(1, omission: "----", separator: " ") },
  truncate_invalid: ->(s) { s.truncate(nil) },
  empty_remove: ->(s) { s.remove("") },
  no_remove: ->(s) { s.remove },
  no_remove_bang: ->(s) { s.remove! },
  literal: ->(s) { s.remove(".") },
  literal_bang: ->(s) { s.remove!("x") },
  unicode: ->(s) { s.remove("🎆") },
  overlap: ->(s) { s.remove("aa") },
  needle: ->(s) { s.remove!("a" * 31) },
  long_needle: ->(s) { s.remove("a" * 100) },
  nul: ->(s) { s.remove("\0") },
  regexp: ->(s) { s.remove!(/[aeiou]/i) },
  multiple: ->(s) { s.remove("x", ".", /bc/) },
  aliasing: ->(s) { s.remove!(s) }
})
indent_inputs = [
  "", "\n", "\n\n", "a", "\r\n", "\r", " \n", "\t", "x\n\t \n  z\n\n", "\n\nx\n", "a\r\nb\nc\r",
  "hello\0world", "日\n本\n語", "x\n\n\té\n z\n", ("x\n" * 180), "\n" * 512, ("\t \n" * 80).freeze,
  "bad\xFF".b.force_encoding("UTF-8"), "ASCII\n".encode("US-ASCII"), "\xFF".b, "hi\n".encode("UTF-16BE"),
  Class.new(String).new("sub\nclass"), "field\n".html_safe,
  "abc".dup.tap { |s| s.instance_variable_set(:@label, 5) },
  "special".dup.tap { |s| def s.gsub!(*args) = "overridden" }
]
indent_tokens = ["a", "\r", "\n", "\t", "\0", "日", " ", "é", "💎"]
300.times { indent_inputs << Array.new(rng.rand(1..64)) { indent_tokens.sample(random: rng) }.join }
indent_ops = {}
[[2], [1, nil, true], [2, "\t"], [3, ">"], [4, ".", 1], [2, "# "], [2, "\0"], [2, "\\"],
 [2, "\\&"], [1, "日"], [2, "\n"], [1, "x".b], [1, false], [0], [-1], [nil], [1.5]].each_with_index do |args, i|
  indent_ops["indent_#{i}"] = ->(s) { s.indent(*args) }
  indent_ops["bang_#{i}"] = ->(s) { s.indent!(*args) }
end
comparisons += compare_group(adapter, indent_inputs, indent_ops)
comparisons += compare_group(adapter, ["x\ny", "\r\n", "x".dup], {
  wide: ->(s) { s.indent!(1024, "\t", true) },
  wider: ->(s) { s.indent(1025) },
  custom_prefix: ->(s) { s.indent(1, "x".dup.tap { |p| def p.*(n) = "#{n}!" }) }
})

# A limit can land inside a combining sequence, an emoji family, a flag,
# Hangul, or a script using different Unicode rules on different engines.
clusters = ["👩🏽‍💻", "🇨🇦", "🇯🇵", "👩‍👩‍👧‍👦", "𝄞", "e\u0301", "א", "हिन्दी", "क्ष", "\r\n",
            "⛵", "血", "♡", "\u200D", "👨‍🦳", "한국", "İ", "\uFE0F", "a", "x", "ä", "Σ", "\0"]
boundaries = clusters.map { |s| "ok#{s}xyz" }
500.times { boundaries << Array.new(rng.rand(2..12)) { clusters.sample(random: rng) }.join }
cuts = (3..28).to_h { |limit| [limit, ->(s) { s.truncate_bytes(limit) }] }
comparisons += compare_group(adapter, boundaries, cuts)

# Literal separators use the same minimum one-character match as Rails'
# atomic groups, including leading and adjacent delimiters. Preserve regex
# and option object behavior when no fast path applies.
delims = [" ", ".", "::", "||", ".*", "\0", "\n", "•", "切", "🗝️", "<br>"]
split_text = ["", "a", "a..b..c", "::a::::b::", "a\r\nb c", " leading whitespace   ",
              "👩🏽‍💻•é•語", "a\0\0z", "a::b::c".html_safe, "a::b::c".b, "a\xFF".b.force_encoding("UTF-8")]
delims.each do |sep|
  split_text.concat([sep, sep * 6, "#{sep}a#{sep}b#{sep}", "a#{sep}#{sep}b#{sep}c"])
end
split_text.concat(Array.new(320) do
  separator = delims.sample(random: rng)
  Array.new(rng.rand(1..10)) { ["", "z", "œ", "👩🏽‍💻", "切", " ", "\n", separator].sample(random: rng) }.join(separator)
end)
ops = { suffix: ->(s) { s.truncate_words(2, omission: "…") },
        none: ->(s) { s.truncate_words(1, omission: "") },
        blank_separator: ->(s) { s.truncate_words(3, separator: "") },
        regular: ->(s) { s.truncate_words(2, separator: /\s*::\s*/, omission: "!") },
        default_hash: ->(s) { s.truncate_words(2, Hash.new("::")) },
        default_proc: ->(s) { s.truncate_words(2, Hash.new { |_, key| key == :separator ? "::" : "er" }) },
        overridden: ->(s) { s.truncate_words(2, {}.tap { |o| def o.[](k) = k == :separator ? "::" : "er" }) } }
delims.each do |sep|
  ops[[:single, sep]] = ->(s) { s.truncate_words(1, separator: sep) }
  ops[[:pair, sep]] = ->(s) { s.truncate_words(2, separator: sep, omission: " !") }
  ops[[:multiple, sep]] = ->(s) { s.truncate_words(4, { separator: sep, omission: "漢" }) }
end
comparisons += compare_group(adapter, split_text, ops)
["", "!", "…", "👩🏽‍💻", "\0", nil, false].each do |suffix|
  cuts = [0, 1, 2, 4, 7, 12, 15, 21, 31].to_h { |n| [n, ->(s) { s.truncate_bytes(n, omission: suffix) }] }
  comparisons += compare_group(adapter, boundaries.first(300) + split_text.first(10), cuts)
end

entities = %w[& &foo; &a1; &1; &; &amp &amp; &#; &#10; &#0; &#x; &#x01; &#XbC; &#Xf0g; &#x12 &é;]
html = [("<&\"'" * 2000), ("&" * 8192), "&" + "z" * 8192 + ";", "&&&&&x;", "<script>\u0000</script>"]
html.concat(labels.first(40)).concat(entities)
html.concat(["".dup, "issue_42".encode("US-ASCII"), "issue_42".b, "é", "SafeBuffer".html_safe,
             "label<em>".html_safe, "tag".html_safe.tap { |s| s.gsub!(/tag/, "<tag>") },
             "issue".dup.tap { |s| def s.to_s = "<override>" },
             Class.new(String).new("user"), "bad\xFF".b.force_encoding("UTF-8")])
["&", "'", '"', "<", ">"].each { |c| html << ("x" * 8192 + c) }
tokens = entities + ["&", ">", "<", "'", '"', ";", "\0", "a", "é", "®", "\n", "a;b&", "#", "0", "x", "X", "🎆"]
2_500.times { html << Array.new(rng.rand(0..45)) { tokens.sample(random: rng) }.join }
comparisons += compare_group(adapter, html, {
  html_escape: ->(s) { ERB::Util.html_escape(s) },
  html_alias: ->(s) { ERB::Util.h(s) },
  unwrapped: ->(s) { ERB::Util.unwrapped_html_escape(s) },
  escape_once: ->(s) { ERB::Util.html_escape_once(s) },
  repeated_escape: ->(s) { ERB::Util.html_escape_once(ERB::Util.html_escape_once(s)) }
})

labels_and_rules = {
  class_label: ->(s) { original.titleize(s) },
  attribute: ->(s) { original.humanize(s) }
}
original.inflections(:en) { |rules| rules.acronym("JSON"); rules.human(/_cnt\z/, " count") }
comparisons += compare_group(adapter, %w[json_api_cnt admin_cnt foo_id], labels_and_rules)
require "active_support/multibyte/unicode"
unicode = ActiveSupport::Multibyte::Unicode
mixed = [
  "", "ascii\0line".dup, "é".freeze, "å".dup, "猫🚆", "€ and \x93curly\x94",
  "a\xE2\x82", "\xF4\x90\x80\x80", "\xC0\xAF", "\xED\xA0\x80", "\x80" * 400,
  "blå".encode("UTF-16LE"), "§".b, "a".encode("US-ASCII"), "\xff".b.force_encoding("US-ASCII"),
  ActiveSupport::SafeBuffer.new("hello\x80"), Class.new(String).new("a\x81"),
  "é".dup.tap { |s| s.instance_variable_set(:@revision, 42) },
  "é".dup.tap { |s| def s.scrub = "custom" },
  "a\x81".dup.tap { |s| def s.scrub = "custom repair" },
  "å".dup.tap { |s| def s.scrub = yield("\x80") }
]
256.times do |byte|
  mixed << [byte].pack("C").force_encoding(Encoding::UTF_8)
end
random_bytes = Random.new(7257)
1024.times do
  item = random_bytes.bytes(random_bytes.rand(1..50)).force_encoding(Encoding::UTF_8)
  mixed << ("➤".dup << item << "Ελλάδα")
end
comparisons += compare_group(adapter, mixed, {
  tidy: ->(s) { unicode.tidy_bytes(s) },
  tidy_force: ->(s) { unicode.tidy_bytes(s, true) },
  tidy_frozen: ->(s) { unicode.tidy_bytes(s.freeze) },
  tidy_escape: ->(s) { ERB::Util.unwrapped_html_escape(s) }
})
adapter.install!(:tidy_bytes)
abort "tidy_bytes missing" unless unicode.method(:tidy_bytes).owner == adapter::FastUnicode
adapter.install!(:squish)
abort "tidy_bytes still enabled" if unicode.method(:tidy_bytes).owner == adapter::FastUnicode
adapter.disable!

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
  truncate: ->(s) { s.truncate(5) },
  remove: ->(s) { s.remove("é") },
  html: ->(s) { ERB::Util.html_escape_once(s) },
  spaces: ->(s) { s.blank? },
  present: ->(s) { s.present? },
  presence: ->(s) { s.presence },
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
if adapter::METHODS.include?(:unwrapped_html_escape)
  custom = Module.new do
    def unwrapped_html_escape(s)
      super.dup
    end
  end
  ERB::Util.singleton_class.prepend(custom)
  adapter.install!(:unwrapped_html_escape)
  abort "overrode a custom escape handler" if adapter.enabled?(:unwrapped_html_escape)
  adapter.disable!
end
puts "#{comparisons} ActiveSupport comparisons passed, plus opt-in, custom rules, GC and thread checks"
