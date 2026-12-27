# frozen_string_literal: true

# Exercise the installed ActiveSupport and I18n versions on the same objects
# before, during and after installation. Compare encoded bytes and mutations.
require "blood_ruby/active_support"
require "active_support/core_ext/string/inflections"

A = BloodRuby::ActiveSupport
F = ActiveSupport::Inflector
K = I18n::Backend::Transliterator::HashTransliterator
B = BloodRuby::Inflector
I18n.enforce_available_locales = false
I18n.backend.store_translations(:de, i18n: { transliterate: { rule: { "ü" => "ue", "ä" => "ae", "ß" => "ss", "猫" => "Katze" } } })
EVENTS = []
I18n.backend.store_translations(:custom, i18n: { transliterate: { rule: lambda { |s|
  EVENTS << s.dup
  $translation = "///#{s.upcase}---"
} } })
I18n.backend.store_translations(:frozen, i18n: { transliterate: { rule: ->(s) { "Crème---gelée".freeze } } })
I18n.backend.store_translations(:latin, i18n: { transliterate: { rule: ->(s) { "Crème".encode("ISO-8859-1") } } })
I18n.backend.store_translations(:fail, i18n: { transliterate: { rule: ->(s) { raise ArgumentError, "broken rule" } } })

def observe(input)
  $translation = nil
  EVENTS.clear
  source = input.dup
  source.freeze if input.frozen?
  result = begin
    output = yield source
    [output.b, output.encoding, output.class, output.frozen?, output.equal?(source), output.equal?($translation)]
  rescue StandardError => error
    [error.class, error.message]
  end
  [result, source.b, source.encoding, EVENTS.dup, $translation&.dup]
end

def exercise
  data = []
  corpus = [
    "", "ABC-123", "plain".b, "München", "Cafe\u0301", "déjà vu", "á Í", "Æsir & Øresund",
    "\u1100\u1161\u11a8", "Ⅳ Ω Å ㎉", "A\u030A\u0301", "\u0301x", "do\u0308ße 東京",
    "Zürich – Straße / 猫 🐾", "Ñ\0Ü", "Café 東京".encode("GB18030"), "x\xffz", "\x80".b.force_encoding("US-ASCII"),
    "Ğ".encode("UTF-16LE"), "é".b, String.new("ABC"), Class.new(String).new("aéß"),
    "Düsseldorf ç ß _ 猫 — 東京" * 24, "e\u0301cole 🚆" * 96, (0x400..0x450).to_a.pack("U*")
  ]
  corpus.each do |s|
    ["?", "-", "none", "", "🇩🇪", "\\1", "\0x", :none, nil, false, 0].each do |replacement|
      data << observe(s) { |t| F.transliterate(t, replacement) }
    end
    [:en, :de].each do |locale|
      ["-", "_", "", "--", "・", nil].each do |sep|
        data << observe(s) { |t| F.parameterize(t, separator: sep, locale: locale) }
        data << observe(s) { |t| F.parameterize(t, preserve_case: true, separator: sep, locale: locale) }
      end
    end
  end
  [:custom, :frozen, :latin, :fail].each do |locale|
    ["Äß 東京", "e\u0301" * 140].each do |s|
      data << observe(s) { |t| F.transliterate(t, locale: locale) }
      ["-", "_", "--", ""].each do |sep|
        data << observe(s) { |t| F.parameterize(t, separator: sep, locale: locale) }
      end
    end
  end

  translator = K.new("ä" => +"ae", "❄" => "")
  table = translator.send(:approximations)
  input = "❄äxé猫" * 96
  capture = -> { data << observe(input) { |s| translator.transliterate(s, "!!") } }
  capture.call
  table["ä"].replace("AAA")
  capture.call
  ["a" * 8, "a" * 9, "u\0v", "\0", "漢", +"X".b, false, nil, 22].each do |value|
    table["ä"] = value
    capture.call
  end
  table.delete("ä")
  capture.call
  table.default = "default"
  capture.call
  table.default_proc = ->(_h, k) { EVENTS << k; "aa" }
  capture.call
  table.default = nil
  translator.instance_variable_set(:@approximations, { "é" => "ee" })
  capture.call
  def translator.approximations
    { "é" => "custom", "ä" => "two" }
  end
  capture.call
  klass = Class.new(K) do
    private

    def approximations = { "ä" => "aye" }
  end
  data << observe(input) { |s| klass.new.transliterate(s) }
  data
end

def check_samples(expected, actual)
  raise "different sample count" unless expected.length == actual.length
  expected.each_with_index do |value, index|
    next if value == actual[index]
    abort "sample #{index} differs\n#{value.inspect[0, 360]}\n#{actual[index].inspect[0, 360]}"
  end
end

def verify_kernels
  count = 0
  # Each successful fast path must agree with this host's Unicode version.
  candidates = (0..0xffff).reject { |n| n.between?(0xd800, 0xdfff) }
  checked = 0
  candidates.each do |cp|
    s = cp.chr(Encoding::UTF_8)
    if (out = B.nfc(s))
      raise "NFC mismatch U+#{cp.to_s(16)}" unless out == s.unicode_normalize(:nfc)
      count += 1
    end
    checked += 1
  end
  ("A".."Z").to_a.concat(("a".."z").to_a).each do |base|
    (0x300..0x36f).each do |mark|
      s = "Ő\0" + base + mark.chr(Encoding::UTF_8) + "猫"
      if (out = B.nfc(s))
        raise "pair mismatch #{s.inspect}" unless out == s.unicode_normalize(:nfc)
        count += 1
      end
      checked += 1
    end
  end
  raise "small NFC table unused" unless count > 40_000
  k = K.new
  defs = k.send(:approximations)
  dict = defs.keys
  rng = Random.new(81)
  500.times do
    n = rng.rand(1..85)
    t = (Array.new(n) { dict.sample(random: rng) } + ["\0ąé", "SS", "אבג"]).join * rng.rand(1..10)
    expected = k.transliterate(t, "??")
    actual = B.approximate(t, defs, "??")
    checked += 1
    next unless actual
    raise "I18n mismatch" unless actual == expected && actual.encoding == expected.encoding
    count += 1
  end
  puts "#{count} of #{checked} direct inputs accelerated, all matched the host"
end

unless ARGV.include?("--quick")
  verify_kernels
end
original = [F.method(:transliterate).owner, K.instance_method(:transliterate).owner]
reference = exercise
A.install!(:transliterate, :parameterize, :tidy_bytes)
if B.respond_to?(:ascii_copy)
  ["", "abc\0def", "name".encode(Encoding::US_ASCII)].each do |value|
    value.freeze
    copy = F.transliterate(value)
    raise "ASCII input must produce an independent copy" if copy.frozen? || copy.equal?(value)
    raise "ASCII bytes or encoding changed" unless copy == value && copy.encoding == value.encoding
    copy << "!"
    raise "changed the caller's input" if value.end_with?("!")
  end
  labeled = +"assigned_to"
  labeled.instance_variable_set(:@origin, :fixture)
  custom = +"abc"
  def custom.dup = "caller-defined"
  [labeled, custom, Class.new(String).new("abc"), "café", "ABC".b, "\xFF", nil].each do |value|
    raise "expected ASCII fallback" unless B.ascii_copy(value).nil?
  end
  raise "lost instance data" unless F.transliterate(labeled).instance_variable_get(:@origin) == :fixture
  raise "bypassed custom dup" unless F.transliterate(custom) == "caller-defined"
end
raise "missing Rails adapter" unless F.method(:transliterate).owner == A::FastMethods
raise "missing I18n adapter" unless K.instance_method(:transliterate).owner == A::FastTransliteration
check_samples(reference, exercise)
A.install!(:transliterate)
check_samples(reference, exercise)
A.install!(:parameterize)
raise "I18n override persisted" unless K.instance_method(:transliterate).owner == original.last
check_samples(reference, exercise)
A.disable!
raise "owner not restored" unless original == [F.method(:transliterate).owner, K.instance_method(:transliterate).owner]
check_samples(reference, exercise)
puts "#{reference.length} Rails and I18n samples matched in four installation states"
