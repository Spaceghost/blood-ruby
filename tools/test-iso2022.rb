# frozen_string_literal: true

# Exercise both halves of the converter independently. A round trip alone
# would miss duplicate mappings and an incorrect choice of shift sequences.
require "tmpdir"
binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
runner = <<~'RUBY'
  enc = ARGV.fetch(0)
  text = File.read(ARGV[1])
  bytes = File.binread(ARGV[2]).force_encoding(enc)
  File.binwrite(ARGV[3], text.encode(enc))
  File.binwrite(ARGV[4], bytes.encode("UTF-8", undef: :replace, invalid: :replace))
  File.read(ARGV[5]).split("\n").each do |hex|
    input = [hex].pack("H*").force_encoding(enc)
    error = "ok"
    begin
      input.encode("UTF-8")
    rescue EncodingError => e
      error = e.class.name
    end
    puts error + ":" + input.encode("UTF-8", invalid: :replace, undef: :replace).unpack1("H*")
  end
RUBY

def compare(label, actual, expected)
  return if actual == expected
  i = (0..expected.bytesize).find { |k| actual.getbyte(k) != expected.getbyte(k) }
  abort "#{label} at byte #{i}, expected #{expected.byteslice(i, 16).inspect}, got #{actual.byteslice(i, 16).inspect}"
end

Dir.mktmpdir("blood-ruby-jis") do |tmp|
  paths = %w[utf8 jis encoded decoded cases].map { |name| File.join(tmp, name) }
  input, raw, forward, reverse, cases = paths
  %w[ISO-2022-JP CP50221].each do |enc|
    text = +""
    (0..65535).each do |cp|
      next if (0xd800..0xdfff).cover?(cp)
      char = cp.chr("UTF-8")
      begin
        char.encode(enc)
        text << char
      rescue Encoding::UndefinedConversionError
        next
      end
    end
    count = text.length
    text << "日本 A 語\nあいうえお\t東京 B"
    rows = [*33..126]
    bytes = +"".b
    ["\e$B", "\e$@"].each do |shift|
      rows.product(rows) { |pair| bytes << shift << pair.pack("CC") << "\e(B" }
    end
    bytes << "\e(I" << [*33..95].pack("C*") << "\x0f" << [*161..223].pack("C*") if enc == "CP50221"
    bytes.force_encoding(enc)
    rng = Random.new(2022)
    samples = ["\e", "\e$", "\e(", "\e(J\\~", "\e(I1\e(B", "\e$(D0!", "\e$B$",
               "\e$@$\"\e(B", "\e$B\x1b(B", "\e$B$!\n$\"", "abc\eXab", "\x0e\x0f"]
    512.times do
      prefix = ["", "\e", "\e(", "\e$", "\e$B", "\e(B", "\e(I", "\e$@"].sample(random: rng)
      samples << prefix.b + rng.bytes(rng.rand(1..24))
    end
    File.binwrite(input, text)
    File.binwrite(raw, bytes)
    File.write(cases, samples.map { |s| s.unpack1("H*") }.join("\n"))
    output = IO.popen([binary, "-e", runner, enc, *paths], &:readlines).map(&:chomp)
    abort "#{enc} probe failed" unless $?.success? && output.size == samples.size
    compare("#{enc} encoder", File.binread(forward), text.encode(enc).b)
    compare("#{enc} decoder", File.binread(reverse), bytes.encode("UTF-8", invalid: :replace, undef: :replace).b)
    samples.each_with_index do |s, i|
      s = s.dup.force_encoding(enc)
      error = "ok"
      begin
        s.encode("UTF-8")
      rescue EncodingError => e
        error = e.class.name
      end
      expected = error + ":" + s.encode("UTF-8", invalid: :replace, undef: :replace).unpack1("H*")
      abort "#{enc} #{s.b.inspect}: expected #{expected}, got #{output[i]}" unless output[i] == expected
    end
    puts "#{enc} matched CRuby for #{count} encodable scalars, #{rows.size**2} JIS pairs in both shift modes and #{samples.size} state changes and errors"
  end
end
