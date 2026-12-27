# frozen_string_literal: true

# Exercise every multibyte slot and every encodable BMP scalar separately.
# A round trip alone would hide differences in CP932's duplicate mappings.
require "tmpdir"
require_relative "japanese"

exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
script = <<~'RUBY'
  input = File.read(ARGV[0])
  bytes = File.binread(ARGV[1]).force_encoding(ARGV[2])
  raise "invalid structural slot" unless bytes.valid_encoding?
  File.binwrite(ARGV[3], input.encode(ARGV[2]))
  File.binwrite(ARGV[4], bytes.encode("UTF-8", undef: :replace))
  puts [bytes.size, bytes.bytesize].join(",")
RUBY
Dir.mktmpdir("blood-ruby-codecs") do |tmp|
  input, raw, forward, reverse = %w[input raw forward reverse].map { |file| File.join(tmp, file) }
  %w[EUC-JP Shift_JIS Windows-31J Big5 ISO-8859-1 Windows-1252].each do |enc|
    text = +""
    (0..65535).each do |code|
      next if (0xd800..0xdfff).cover?(code)
      char = code.chr("UTF-8")
      begin
        char.encode(enc)
      rescue Encoding::UndefinedConversionError
        next
      end
      text << char
    end
    bytes = (0..127).to_a.pack("C*")
    if enc == "ISO-8859-1" || enc == "Windows-1252"
      bytes << (128..255).to_a.pack("C*")
    else
      slots(enc).each { |octets| bytes << octets.pack("C*") }
    end
    bytes.force_encoding(enc)
    File.binwrite(input, text)
    File.binwrite(raw, bytes)
    size = IO.popen([exe, "-e", script, input, raw, enc, forward, reverse], &:read)
    abort "#{enc} size mismatch" unless $?.success? && size == "#{bytes.size},#{bytes.bytesize}\n"
    abort "#{enc} encoder mismatch" unless File.binread(forward) == text.encode(enc).b
    abort "#{enc} decoder mismatch" unless File.binread(reverse) == bytes.encode("UTF-8", undef: :replace).b
    puts "#{enc} matched CRuby on #{text.size} encodable scalars and #{bytes.size} input sequences"
  end

  # The table for validation differs from the converter. Include every
  # possible lead and trail and terminate each pair with an ASCII NUL
  # so an incomplete lead cannot consume the next pair.
  bytes = (0..65535).map { |n| [n, 0].pack("nC") }.join.force_encoding("Big5")
  File.binwrite(raw, bytes)
  check = <<~'RUBY'
    s = File.binread(ARGV[0]).force_encoding("Big5")
    File.binwrite(ARGV[1], s.scrub)
    File.binwrite(ARGV[2], s.encode("UTF-8", invalid: :replace, undef: :replace))
    puts s.size
  RUBY
  size = IO.popen([exe, "-e", check, raw, forward, reverse], &:read)
  abort "Big5 malformed length mismatch" unless $?.success? && size == "#{bytes.size}\n"
  abort "Big5 scrub mismatch" unless File.binread(forward) == bytes.scrub.b
  abort "Big5 replacement mismatch" unless File.binread(reverse) == bytes.encode("UTF-8", invalid: :replace, undef: :replace).b
  puts "Big5 matched CRuby on length, scrub and conversion of all 65,536 byte pairs"
end
