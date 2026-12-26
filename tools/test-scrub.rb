# frozen_string_literal: true

# Compare exact bytes and block boundaries. A matching replacement count
# alone would miss a wrong split in the middle of a broken sequence.
require "tmpdir"
exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
program = <<~'RUBY'
  text = File.binread(ARGV[0]).force_encoding(ARGV[1])
  File.binwrite(ARGV[2], text.scrub)
  boundaries = []
  marker = "!".encode(ARGV[1])
  result = text.scrub! do |bad|
    raise unless bad.encoding == text.encoding && !bad.valid_encoding?
    boundaries << bad.bytesize
    bad.bytes.each { |c| boundaries << c }
    marker
  end
  raise unless result.equal?(text) && text.encoding == Encoding.find(ARGV[1])
  File.binwrite(ARGV[3], text)
  File.binwrite(ARGV[4], boundaries.pack("C*"))
RUBY

rng = Random.new(1252)
inputs = [rng.bytes(8192)]
# Shortest and longest legal encodings, surrogate ranges and cut-off characters.
edges = [0, 127, 128, 143, 144, 159, 160, 191, 192, 194, 223, 224, 237, 239, 240, 244, 245, 255]
inputs << edges.product(edges, edges).flatten.pack("C*")
encodings = %w[UTF-8 UTF-16LE UTF-16BE UTF-32LE UTF-32BE US-ASCII ASCII-8BIT
               ISO-8859-1 Windows-1252 EUC-JP Shift_JIS Windows-31J GB18030 CESU-8]
Dir.mktmpdir("blood-ruby-scrub") do |dir|
  path, clean, changed, trace = %w[input clean changed trace].map { |name| File.join(dir, name) }
  encodings.each do |enc|
    count = 0
    inputs.each do |bytes|
      File.binwrite(path, bytes)
      system(exe, "-e", program, path, enc, clean, changed, trace, exception: true)
      raw = bytes.dup.force_encoding(enc)
      expected = raw.scrub
      boundaries = +"".b
      marker = "!".encode(enc)
      raw.scrub! do |bad|
        count += 1
        boundaries << [bad.bytesize].pack("C") << bad.b
        marker
      end
      {trace => boundaries, clean => expected.b, changed => raw.b}.each do |output, reference|
        actual = File.binread(output)
        next if actual == reference
        i = 0
        i += 1 while actual.getbyte(i) == reference.getbyte(i)
        abort "#{enc} #{File.basename(output)} byte #{i} differs. Expected #{reference.byteslice(i, 16).inspect}, got #{actual.byteslice(i, 16).inspect}"
      end
    end
    puts "#{enc} matched CRuby on #{count} invalid sequences"
  end
end
