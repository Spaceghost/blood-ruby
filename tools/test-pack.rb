# frozen_string_literal: true

# Treat the host Ruby as a wire-format oracle. Compare bytes, encodings,
# error classes and the position left for the next directive. Never print
# or reconstruct a native pointer. Reference directives have VM unit tests.
require "tmpdir"

binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
runner = <<~'RUBY'
  def wire(value)
    if value.is_a?(String)
      value.encoding.name + ":" + value.unpack1("H*")
    elsif value.is_a?(Float)
      [value].pack("G").unpack1("H*")
    else
      value.to_s
    end
  end

  def evaluate(line)
    op, format, arg = line.split(" ", 3)
    if op == "i"
      values = arg.split(",").map { |s| s.to_i }
      return wire(values.pack(format))
    end
    if op == "f"
      values = arg.split(",").map { |s| s.to_f }
      return wire(values.pack(format))
    end
    bytes = [arg[1..-1]].pack("H*")
    if op == "p"
      wire([bytes].pack(format))
    elsif op == "b"
      buf = +"seed"
      value = [bytes].pack(format, buffer: buf)
      raise unless value.equal?(buf)
      wire(buf)
    else
      bytes.unpack(format + "a*").map { |x| wire(x) }.join("|")
    end
  rescue ArgumentError, TypeError, RangeError => e
    "!" + e.class.name
  end
RUBY

# Include the position of leading zeros in each high-bit group and values
# which cross both 63-bit group and 64-bit integer boundaries.
rng = Random.new(0xB100D)
fixtures = []
numbers = [0, 1, 42, 127, 128, 255, 16383, 16384]
[7, 31, 32, 60, 62, 63, 64, 65, 126, 127, 128, 189, 256, 521, 2048].each do |bits|
  numbers.concat([2**bits - 1, 2**bits, 2**bits + 1, rng.rand(2**bits)])
end
%w[w* j* J>* C* c* n* S!* V* L!* l>* q>* Q<*].each do |fmt|
  fixtures << "i #{fmt} #{numbers.join(",")}"
  fixtures << "i #{fmt} #{numbers.map(&:-@).join(",")}"
  bytes = numbers.pack(fmt)
  fixtures << "u #{fmt} x#{bytes.unpack1("H*")}"
end
%w[f* F* e* g* d* D* G* E*].each do |fmt|
  floats = [0.0, -0.0, 1.5, -0.25, 3.125, 2.0**-95, 2.0**65, 2.0**-149]
  fixtures << "f #{fmt} #{floats.join(",")}"
  fixtures << "u #{fmt} x#{floats.pack(fmt).unpack1("H*")}"
end
points = [0, 1, 127, 128, 2047, 2048, 0xd800, 0xffff, 0x10000, 0x10ffff, 0x110000,
          0x1fffff, 0x200000, 0x3ffffff, 0x4000000, 0x7fffffff]
fixtures << "i U* #{points.join(",")}"
fixtures << "u U* x#{points.pack("U*").unpack1("H*")}"
samples = ["".b, "=\r\n", "==tail", "=3D=fe=4=41", "ab \ncd\t\n", "ab\xFF\x00".b,
           "\n".b, (0..255).to_a.pack("C*"), "a" * 73]
[1, 2, 3, 4, 5, 6, 7, 8, 9, 15, 16, 17, 44, 45, 46, 63, 64, 65, 72, 73, 74, 127, 256, 512].each do |n|
  samples << rng.bytes(n)
end
samples.each do |bytes|
  %w[M M* M0 M1 M2 M17 M72 m m0 m3 m57 u u* u0 u2 u4 u8 u63 u99].each do |fmt|
    fixtures << "p #{fmt} x#{bytes.unpack1("H*")}"
    fixtures << "b #{fmt} x#{bytes.unpack1("H*")}"
    fixtures << "u #{fmt} x#{[bytes].pack(fmt).unpack1("H*")}"
  end
end
malformed = ["A", "AA=", "aA==", "AB==", "AAB=", "aA==\n", "dGV%zdA==", "YQ==tail", "dGVzdA==",
             "\x80".b, "\x80\x7F\xFF".b, "\xf0\x80".b, "\xFC\x80\x80\x80\x80\x80".b]
300.times { malformed << rng.bytes(rng.rand(1..56)) }
(samples + malformed).each do |bytes|
  %w[u M m m0 U* w* w1].each { |fmt| fixtures << "u #{fmt} x#{bytes.unpack1("H*")}" }
end

oracle = Object.new
oracle.instance_eval(runner)
Dir.mktmpdir("blood-ruby-pack") do |dir|
  file = File.join(dir, "cases")
  File.write(file, fixtures.join("\n"))
  program = runner + 'File.read(ARGV[0]).split("\n").each { |line| puts evaluate(line) }'
  actual = IO.popen([binary, "-e", program, file], &:readlines).map(&:chomp)
  abort "pack probe failed" unless $?.success?
  abort "expected #{fixtures.length} rows, got #{actual.length}" if actual.length != fixtures.length
  mismatches = 0
  fixtures.each_with_index do |line, i|
    expected = oracle.evaluate(line)
    next if expected == actual[i]

    warn "#{line[0, 96]} expected #{expected[0, 98].inspect}, got #{actual[i][0, 98].inspect}" if mismatches < 10
    mismatches += 1
  end
  abort "#{mismatches}/#{fixtures.length} pack comparisons failed" if mismatches > 0
end
puts "#{fixtures.length} pack and unpack wire comparisons passed"
