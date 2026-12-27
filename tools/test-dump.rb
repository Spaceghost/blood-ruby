# frozen_string_literal: true

require "rbconfig"

# Generate scalar values once on the host. Include each byte and both sides
# of Unicode encoding boundaries, omitting UTF-16 surrogate code points.
binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
random = Random.new(1172)
scalars = [0x7f, 0x80, 0x7ff, 0x800, 0xd7ff, 0xe000, 0xffff, 0x10000, 0xfffff, 0x100000, 0x10ffff]
scalars += Array.new(5000) { random.rand(0..0x10ffff) }.reject { |n| (0xd800..0xdfff).cover?(n) }

program = <<~'RUBY'
  def compare(string)
    dump = string.dump
    round_trip = dump.undump
    puts [dump, dump.encoding.name, round_trip.encoding.name, round_trip.bytes.join(",")].join(" ")
  end
  256.times { |byte| compare([byte].pack("C")) }
  SCALARS.each { |cp| compare([cp].pack("U")) }
  ["UTF-16LE", "UTF-16BE", "UTF-32LE", "UTF-32BE"].each do |encoding|
    compare("quote \" ◆\n🏁".encode(encoding))
  end
  compare('#{never_eval} #@field #$global ##')
  compare("\\x80\\uabcd")
  ['"\u{10ffff d7ff e000}"', '"\u{}"', '"\uA"', '"\u{d800}"', '"\u{110000}"', '"\x"',
   '"\x3g"', '"\x00".force_encoding("bad")', '"x".upcase', '"unfinished', 'unquoted',
   '"\u0001".force_encoding("US-ASCII")', '"\p\#"', '"\x1B"', '"\0"'].each do |source|
    begin
      puts source.undump.bytes.join(",")
    rescue => error
      puts error.class
    end
  end
RUBY
program = program.sub("SCALARS", scalars.inspect)

def probe(command, program)
  rows = IO.popen([*command, "-e", program], &:readlines)
  abort "Dump probe failed on #{command.first}" unless $?.success?
  rows
end

expected = probe([RbConfig.ruby, "--disable-gems"], program)
actual = probe([binary], program)
abort "expected #{expected.size} rows, got #{actual.size}" unless expected.size == actual.size && !expected.empty?
bad = expected.each_index.reject { |i| expected[i] == actual[i] }
bad.first(10).each { |i| warn "row #{i} expected #{expected[i].chomp}, got #{actual[i].chomp}" }
abort "#{bad.size}/#{expected.size} dump comparisons failed" unless bad.empty?
puts "#{expected.size} byte, scalar, encoding and malformed dump comparisons passed"
