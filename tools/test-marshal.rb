# frozen_string_literal: true

# Use only local, trusted fixtures. Loading Marshal records can invoke Ruby
# code. Never feed user-controlled or downloaded records into this test.
require "tmpdir"
require "stringio"

binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
fixtures = <<~'RUBY'
  require "stringio"

  module Wire
    class Packet
      def initialize
        @body = "λ"
        @next = self
      end
    end

    class Pairs < Hash; end
    class Label < String; end
    Entry = Struct.new(:key, :value)

    class Custom
      def marshal_dump
        [:ok, self]
      end
      def marshal_load(fields)
        GC.start
        raise "broken link in custom object" unless fields.first == :ok && fields.last.equal?(self)
      end
    end

    class Payload
      def _dump(_remaining)
        "red\x00\xff".b
      end
      def self._load(bytes)
        GC.start
        raise "broken byte payload" unless bytes == "red\x00\xff".b
        new
      end
    end

    def self.fixtures
      small = (-300..300).to_a
      large = []
      [8, 16, 24, 30, 31, 32, 48, 62, 63, 64, 65, 127, 128, 256, 521].each do |power|
        n = 2**power
        large.concat([n-1, n, n+1, -n-1, -n, -n+1])
      end
      floats = [0.0, -0.0, 1.0, -0.25, 0.0001, 0.00001, 200.0, 142.0, 1.0e25,
                3.141592653589793, Float::NAN, Float::INFINITY, -Float::INFINITY]
      bytes = ["ab", "ab".b, "foo".encode("US-ASCII"), "\xFF".b, "ñ".encode("ISO-8859-1")]
      %w[UTF-16 UTF-32 UTF-16LE UTF-32BE].each { |enc| bytes << "A🍕".encode(enc) }
      symbols = bytes.map(&:to_sym)
      shared = "same"
      cycle = [shared, shared]
      cycle << cycle
      defaults = Hash.new(:absent)
      defaults[nil] = false
      defaults[:a] = nil
      pairs = Pairs.new
      pairs[1] = :two
      token = Label.new("news")
      token.instance_variable_set(:@id, 10)
      custom = Custom.new
      [
        [:trivial, [nil, true, false, :test, :test]],
        [:small, small], [:large, large], [:floats, floats], [:bytes, bytes],
        [:symbols, [symbols, symbols.dup, :E, :encoding, shared, shared]],
        [:cycle, cycle], [:defaults, defaults], [:subtypes, [pairs, token, token]],
        [:classes, [Packet, Wire, String, Wire, Packet]], [:packet, Packet.new],
        [:shared_encoding, ["日本".encode("EUC-JP"), "語".encode("EUC-JP"), /a/e, shared, shared]],
        [:record, Entry.new(:name, shared)], [:range, [1..7, 8...10, (3..), (..2)]],
        [:regexp, /x\d+/im], [:rational, Rational(-3, 11)],
        [:patterns, [/a/u, /a/n, /a/s, /a/e, /é/, /\u{00e9}/, /\xFF/n,
                     Regexp.new("あ".encode("EUC-JP")), Regexp.new("\xff".b)]],
        [:hooks, [custom, custom, Payload.new, shared, shared]]
      ]
    end
  end
RUBY
eval(fixtures, TOPLEVEL_BINDING, "fixtures.rb")
Dir.mktmpdir("blood-ruby-marshal") do |tmp|
  records = Wire.fixtures
  # Also send deterministic, finite IEEE-754 patterns through the loader.
  random = Random.new(43)
  samples = Array.new(512) { random.bytes(8).unpack1("G") }.select(&:finite?)
  reference = records.map { |_, obj| Marshal.dump(obj) }
  reference << Marshal.dump(samples)
  File.binwrite(File.join(tmp, "source"), reference.join)
  script = File.join(tmp, "test.rb")
  File.write(script, fixtures + <<~'RUBY')
    dir = ARGV.first
    io = StringIO.new(File.binread(dir + "/source"))
    Wire.fixtures.each do |name, obj|
      File.binwrite(dir + "/" + name.to_s, Marshal.dump(obj))
      loaded = Marshal.load(io)
      GC.start
      File.binwrite(dir + "/" + name.to_s + ".again", Marshal.dump(loaded))
    end
    File.binwrite(dir + "/samples.again", Marshal.dump(Marshal.load(io)))
    raise "unread data" unless io.eof?
  RUBY
  system(binary, script, tmp, exception: true)
  mismatches = []
  (records + [[:samples, samples]]).each_with_index do |(label, _), i|
    names = ["#{label}.again"]
    names.unshift(label.to_s) unless label == :samples
    names.each do |name|
      encoded = File.binread(File.join(tmp, name))
      expected = reference.fetch(i)
      if encoded != expected
        pos = (0...[expected.bytesize, encoded.bytesize].max).find { |k| expected.getbyte(k) != encoded.getbyte(k) }
        mismatches << "#{name} byte #{pos}: expected #{expected.byteslice(pos, 28).inspect}, got #{encoded.byteslice(pos, 28).inspect}"
        next
      end
      loaded = Marshal.load(encoded)
      if label == :cycle
        raise "lost identity" unless loaded[0].equal?(loaded[1]) && loaded.equal?(loaded.last)
      end
    end
  end
  abort mismatches.join("\n") unless mismatches.empty?
  puts "#{records.length} fixtures match byte for byte in both directions, plus #{samples.length} finite float records"
end
