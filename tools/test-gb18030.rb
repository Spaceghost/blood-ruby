# frozen_string_literal: true

# Check all Unicode scalar values against the comparison build of CRuby
# without placing raw binary data in a shell argument or in repository files.
require "tmpdir"

exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
Dir.mktmpdir("blood-ruby-gb") do |tmp|
  input = File.join(tmp, "utf8")
  output = File.join(tmp, "gb18030")
  roundtrip = File.join(tmp, "utf8-again")
  count = 0
  File.open(input, "wb") do |file|
    (0..0x10ffff).each_slice(4096) do |points|
      points.reject! { |cp| (0xd800..0xdfff).cover?(cp) }
      count += points.size
      file.write(points.pack("U*"))
    end
  end
  script = <<~RUBY
    source = File.read(ARGV[0])
    gb = source.encode("GB18030")
    File.binwrite(ARGV[1], gb)
    File.binwrite(ARGV[2], gb.encode("UTF-8"))
  RUBY
  system(exe, "-e", script, input, output, roundtrip, exception: true)
  source = File.binread(input).force_encoding("UTF-8")
  abort "encoder mismatch" unless File.binread(output) == source.encode("GB18030").b
  abort "decoder mismatch" unless File.binread(roundtrip) == source.b
  puts "#{count} scalar values matched CRuby in both directions"
end
