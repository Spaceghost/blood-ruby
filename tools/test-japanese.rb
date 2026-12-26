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
  %w[EUC-JP Shift_JIS Windows-31J ISO-8859-1 Windows-1252].each do |enc|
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
end
