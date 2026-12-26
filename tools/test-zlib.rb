# frozen_string_literal: true

# The encoders can legitimately choose different blocks, Huffman trees and
# gzip timestamps. Check the decoded bytes in *both* directions.
require "tmpdir"
require "zlib"
require "stringio"

exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
rng = Random.new(0xB100D)
inputs = ["".b, "\x00".b, (0..255).to_a.pack("C*"), ("Æøλ💎\n" * 503).b,
          rng.bytes(32_767), rng.bytes(32_768), rng.bytes(65_537),
          ("ruby" * 24_000 + rng.bytes(512) + "ruby" * 8_400).b]
levels = [0, 1, 6, 9]
encode = <<~'RUBY'
  def encode(source, level)
    stream = Zlib::Deflate.new(level, -Zlib::MAX_WBITS)
    stream << source.byteslice(0, source.bytesize / 2)
    stream << source.byteslice(source.bytesize / 2..-1)
    raw = stream.finish
    stream.close
    output = StringIO.new("".b)
    writer = Zlib::GzipWriter.new(output, level)
    writer.mtime = 123456789
    writer.orig_name = "fixture.bin"
    writer.comment = "binary data"
    writer.write(source)
    writer.finish
    [Zlib.deflate(source, level), raw, output.string]
  end

  def decode(bytes, mode)
    case mode
    when 0 then Zlib.inflate(bytes)
    when 1
      reader = Zlib::Inflate.new(-Zlib::MAX_WBITS)
      data = reader.inflate(bytes) + reader.finish
      reader.close
      data
    when 2
      reader = Zlib::GzipReader.new(StringIO.new(bytes))
      raise "metadata" unless reader.mtime.to_i == 123456789 && reader.orig_name == "fixture.bin" && reader.comment == "binary data"
      data = reader.read.b
      reader.close
      data
    end
  end

  def checksums(bytes)
    [Zlib.crc32(bytes, 0x80001234), Zlib.adler32(bytes, 0x12121212)].pack("V2")
  end
RUBY
eval(encode, binding, __FILE__)
Dir.mktmpdir("blood-ruby-zlib") do |dir|
  script = File.join(dir, "interop.rb")
  File.write(script, "require 'zlib'\nrequire 'stringio'\n" + encode + <<~'RUBY')
    ARGV.each do |base|
      data = File.binread(base)
      level = File.binread(base + ".level").to_i
      raise "checksums #{base}" unless File.binread(base + ".sum") == checksums(data)
      encode(data, level).each_with_index do |bytes, i|
        name = base + "." + i.to_s
        raise "CRuby to Blood Ruby #{name}" unless decode(File.binread(name), i) == data
        File.binwrite(name + ".br", bytes)
      end
    end
  RUBY
  variants = inputs.product(levels)
  paths = variants.each_with_index.map do |(source, level), index|
    base = File.join(dir, index.to_s)
    File.binwrite(base, source)
    File.binwrite(base + ".level", level.to_s)
    File.binwrite(base + ".sum", checksums(source))
    encode(source, level).each_with_index { |data, i| File.binwrite("#{base}.#{i}", data) }
    base
  end
  system(exe, script, *paths, exception: true)
  variants.each_with_index do |(source, level), index|
    3.times do |mode|
      bytes = File.binread("#{paths[index]}.#{mode}.br")
      abort "Blood Ruby to CRuby #{source.bytesize} bytes, level #{level}, mode #{mode}" unless decode(bytes, mode) == source
    end
  end
  puts "#{variants.length * 3} zlib, raw DEFLATE and gzip streams matched both ways, including checksums and gzip metadata"
end
