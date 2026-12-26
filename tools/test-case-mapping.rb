# frozen_string_literal: true

# Compare every Unicode scalar with the reference interpreter. Split the
# corpus to bound the VM's live object count during per-character titlecase.
require "tmpdir"

exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
Dir.mktmpdir("blood-ruby-casing") do |dir|
  source = File.join(dir, "input")
  result = File.join(dir, "result")
  count = 0
  script = <<~'RUBY'
    s = File.read(ARGV[0])
    pieces = [s.upcase, s.downcase, s.swapcase, s.downcase(:fold), s.chars.map(&:capitalize).join]
    File.binwrite(ARGV[1], pieces.join("\0"))
  RUBY
  (0..0x10ffff).each_slice(65_536) do |scalars|
    scalars.reject! { |c| (0xd800..0xdfff).cover?(c) }
    s = scalars.pack("U*")
    File.binwrite(source, s)
    system(exe, "-e", script, source, result, exception: true)
    expected = [s.upcase, s.downcase, s.swapcase, s.downcase(:fold), s.chars.map(&:capitalize).join].join("\0")
    actual = File.binread(result)
    unless actual == expected.b
      index = (0...[expected.bytesize, actual.bytesize].max).find { |i| actual.getbyte(i) != expected.getbyte(i) }
      abort "U+#{scalars.first.to_s(16)}..U+#{scalars.last.to_s(16)} mismatch at byte #{index}"
    end
    count += scalars.length
  end
  puts "upcase, downcase, swapcase, fold and capitalize match for #{count} Unicode scalars"
end
