# frozen_string_literal: true

# Compare the Blood scalar tables against the active Rails version. Keep this
# exhaustive check separate from the short cross-engine component smoke test.
require "active_support/core_ext/object/blank"
require "active_support/core_ext/erb/util"
require "blood_ruby/inflector"

reference = ERB::Util.method(:xml_name_escape)
adapter = BloodRuby::Inflector.method(:xml_name_escape)
checked = 0
(0..0x10ffff).each do |codepoint|
  next if (0xd800..0xdfff).cover?(codepoint)

  char = codepoint.chr(Encoding::UTF_8)
  [char + "x", "x" + char].each do |name|
    expected = reference.call(name)
    result = adapter.call(name)
    next if result == expected && result.encoding == expected.encoding &&
            result.equal?(name) == expected.equal?(name) && result.frozen? == expected.frozen?
    abort "U+%04X %p: expected %p, got %p" % [codepoint, name, expected, result]
  end
  checked += 1
end
abort "incomplete scalar coverage" unless checked == 1_112_064
puts "#{checked} Unicode scalars matched at both XML name positions"
