# frozen_string_literal: true

# Check all Unicode scalar values against the comparison build of CRuby
# without placing raw binary data in a shell argument or in repository files.
require "tmpdir"

exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
encodings = ARGV.drop(1)
encodings = %w[GB18030 CESU-8 UTF-16LE UTF-16BE UTF-32LE UTF-32BE] if encodings.empty?
Dir.mktmpdir("blood-ruby-unicode") do |tmp|
  input = File.join(tmp, "utf8")
  output = File.join(tmp, "encoded")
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
    encoded = source.encode(ARGV[3])
    File.binwrite(ARGV[1], encoded)
    File.binwrite(ARGV[2], encoded.encode("UTF-8"))
  RUBY
  source = File.binread(input).force_encoding("UTF-8")
  encodings.each do |encoding|
    system(exe, "-e", script, input, output, roundtrip, encoding, exception: true)
    abort "#{encoding} encoder mismatch" unless File.binread(output) == source.encode(encoding).b
    abort "#{encoding} decoder mismatch" unless File.binread(roundtrip) == source.b
    puts "#{encoding}: #{count} scalar values matched CRuby in both directions"
  end
end
