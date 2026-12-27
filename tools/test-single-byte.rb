# frozen_string_literal: true

# Compare every possible byte on each ASCII-compatible single-byte encoding
# with a Unicode transcoder. Discover the pages on the reference CRuby.
require "rbconfig"
exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
names = Encoding.list.select do |enc|
  next false if ["ASCII-8BIT", "ISO-8859-1", "Windows-1252"].include?(enc.name)
  next false unless enc.ascii_compatible? && (128..255).all? { |b| b.chr.force_encoding(enc).valid_encoding? }
  begin
    Encoding::Converter.new(enc, "UTF-8")
    Encoding::Converter.new("UTF-8", enc)
    true
  rescue Encoding::ConverterNotFoundError
    false
  end
end.map(&:name).sort
abort "expected 51 pages, got #{names.length}" unless names.length == 51
constants = names.map { |name| Encoding.constants(false).select { |n| Encoding.const_get(n) == Encoding.find(name) }.sort }
program = <<~'RUBY'
  names = ENCODING_NAMES
  constants = ENCODING_CONSTANTS
  def hex(s)
    s.unpack1("H*")
  end
  names.each_with_index do |name, i|
    enc = Encoding.find(name)
    raise name unless Encoding.list.include?(enc)
    constants[i].each { |k| raise k.to_s unless Encoding.const_get(k).equal?(enc) }
    puts [name, enc.names.sort.join(","), enc.ascii_compatible?, enc.dummy?].join(" ")
    enc.names.each { |key| raise key unless Encoding.find(key).equal?(enc) }
    (0..255).each do |b|
      c = b.chr(enc)
      parts = [name, b, c.valid_encoding?, c.ord, c.length, hex(c.scrub),
               hex(c.upcase), hex(c.downcase), hex(c.capitalize), hex(c.swapcase), hex(c.downcase(:fold))]
      begin
        u = c.encode("UTF-8")
        parts << hex(u) << hex(u.encode(enc))
      rescue Encoding::UndefinedConversionError
        parts << "undefined" << hex(c.encode("UTF-8", undef: :replace))
      end
      puts parts.join(" ")
    end
  end
RUBY
program = program.sub("ENCODING_NAMES", names.inspect).sub("ENCODING_CONSTANTS", constants.inspect)

def probe(command, program)
  rows = IO.popen([*command, "-e", program], &:readlines)
  abort "Single-byte probe failed on #{command.first}" unless $?.success?
  rows
end

expected = probe([RbConfig.ruby, "--disable-gems"], program)
actual = probe([exe], program)
abort "expected #{expected.size} rows, got #{actual.size}" unless expected.size == actual.size && expected.size == 257 * names.size
bad = expected.each_index.reject { |i| expected[i] == actual[i] }
bad.first(6).each { |i| warn "Expected #{expected[i].chomp}, got #{actual[i].chomp}" }
abort "#{bad.size} single-byte mismatches" unless bad.empty?
puts "#{names.size} encodings and #{names.size * 256} byte cases matched"
