#!/usr/bin/env ruby
# frozen_string_literal: true

# Compare native pipes, file lists and descriptors. The embedded VM tests
# intentionally run without operating-system handles.
require "open3"
require "rbconfig"
require "tmpdir"

engine = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
abort "build blood-ruby first" unless File.executable?(engine)
checks = 0
Dir.mktmpdir("blood-ruby-input-") do |dir|
  compare = lambda do |code, data = "", args = []|
    outputs = [[RbConfig.ruby, "--disable-gems"], [engine]].map do |cmd|
      out, err, status = Open3.capture3("timeout", "--kill-after=2s", "20s", *cmd, "-e", code, *args, chdir: dir,
                                       stdin_data: data.b, binmode: true)
      abort "#{cmd.first} failed on #{code}\n#{err}" unless status.success?
      out
    end
    unless outputs[0] == outputs[1]
      abort "#{code}\nCRuby: #{outputs[0][0, 240].inspect}\nBlood Ruby: #{outputs[1][0, 240].inspect}"
    end
    checks += 1
  end
  File.binwrite(File.join(dir, "first"), "alpha\nbeta\n")
  File.binwrite(File.join(dir, "last"), "gamma\ndelta\n")
  File.binwrite(File.join(dir, "empty"), "")
  compare.call(<<~'RUBY')
    File.binwrite("ranges", "abcdefghijk")
    File.open("ranges", "r+b") do |f|
      p f.pread(3, 1), f.pos
      b = +"old data"
      p f.pread(2, 9, b).equal?(b), b, b.encoding.name
      p f.getbyte, f.pread(4, 5), f.readpartial(2)
      f.ungetbyte("z")
      p f.pread(1, 2), f.getbyte
      p f.pwrite("XYZ", 3), f.pos, f.read(4)
      begin
        f.pread(2, -1, b)
      rescue => e
        p e.class, b
      end
      begin
        f.pread(2, 99, b)
      rescue => e
        p e.class, b
      end
      p f.pread(20,0), f.pos
    end
  RUBY
  compare.call(<<~'RUBY')
    class Str
      def to_s; "hello"; end
    end
    class Offset
      def to_int; 2; end
    end
    File.open("positioned", "w+b") do |f|
      p f.pwrite(Str.new, Offset.new)
      p f.pos, f.pread(12, 0).bytes
      begin
        f.pwrite("xy", -1)
      rescue => e
        p e.class
      end
    end
    r,w = IO.pipe
    begin
      r.pread(1, 1)
    rescue => e
      p e.class
    end
    r.close
    w.close
  RUBY
  # Exercise reads that cross a buffer boundary and replay the same mixed
  # sequence of buffered and unbuffered operations on each interpreter.
  compare.call(<<~'RUBY')
    body = "a"*8191 + "雪\n" + "b"*8192 + "end\n"
    File.write("large-input", body)
    File.open("large-input", "r:utf-8") do |f|
      p f.gets(8192).bytesize, f.gets, f.gets.bytesize, f.eof?
      f.rewind
      p f.getbyte
      f.ungetc("X")
      p f.readpartial(20000).bytesize, f.readpartial(20000).bytesize
      f.rewind
      p f.gets.bytesize
      begin
        p f.sysread(3)
      rescue => e
        p e.class
      end
      f.rewind
      8191.times { f.getbyte }
      p f.getc, f.getbyte, f.pos
    end
  RUBY
  compare.call(<<~'RUBY')
    File.write("pushback.txt", "abc\ndefgh\nxy\n")
    File.open("pushback.txt") do |f|
      seed = 10243
      4500.times do
        seed = (1664525*seed+1013904223) & 0xffffffff
        m = seed % 19
        begin
          v = case m
              when 0 then f.ungetc("xx\nyz")
              when 1 then f.ungetbyte("ab")
              when 2 then f.ungetbyte(65)
              when 3 then f.pos
              when 4 then f.tell
              when 5 then f.flush; :ok
              when 6 then f.getc
              when 7 then f.getbyte
              when 8 then f.read(3)
              when 9 then f.read(0)
              when 10 then f.readpartial(7)
              when 11 then f.gets
              when 12 then f.gets(3)
              when 13 then f.eof?
              when 14 then f.rewind
              when 15 then f.seek(5, IO::SEEK_SET)
              when 16 then f.seek(1, IO::SEEK_CUR)
              when 17 then f.read_nonblock(2)
              when 18 then f.read
              end
          p v
        rescue => e
          p e.class
        end
      end
    end
  RUBY
  compare.call(<<~'RUBY')
    File.write("pushback.txt", "zero\nsecond line\n")
    File.open("pushback.txt") do |io|
      p io.ungetc("0123456789012"), io.pos, io.read(4), io.pos
      p io.ungetc(233), io.getc, io.pos
      io.ungetbyte("wxy")
      p io.readpartial(50), io.pos, io.gets, io.pos, io.gets, io.eof?
      io.ungetbyte(-1)
      p io.pos, io.eof?, io.getbyte, io.eof?
      io.ungetbyte(2**100 + 42)
      p io.getbyte
      io.rewind
      p io.gets
      io.ungetc("xy")
      io.seek(0,IO::SEEK_CUR)
      p io.pos, io.read(3)
      io.ungetc("a")
      begin
        io.sysread(2)
      rescue => e
        p e.class
      end
      io.rewind
      p io.read
    end
  RUBY
  compare.call(<<~'RUBY')
    r,w = IO.pipe
    w.write("test\nend")
    w.close
    r.ungetc("abc")
    p r.readpartial(4), r.gets, r.read
    r.ungetbyte("z")
    p r.eof?, r.read_nonblock(12), r.eof?
    r.close
    begin
      STDOUT.ungetc(0)
    rescue => e
      p e.class
    end
  RUBY
  compare.call(<<~'RUBY', "abc\ndef\n")
    STDIN.ungetc("雪")
    p STDIN.getc, STDIN.gets
    STDIN.ungetbyte(10)
    p STDIN.read
  RUBY
  compare.call('p [STDIN.fileno, STDIN.equal?($stdin), STDIN.eof?, STDIN.read, STDIN.read(1)]')
  compare.call('p [$stdin.getc, STDIN.getc, STDIN.gets(chomp: true), $stdin.read.bytes, $stdin.eof?]',
               "ë猫:bytes\r\n\0\xFF")
  compare.call('p [ARGF.gets, $_, $., $FILENAME, ARGF.read(8), ARGF.getc, ARGF.readlines, ARGV, $.]',
               "stdin\n", %w[first - empty last])
  compare.call('p [ARGF.read(4), ARGF.read(9), ARGF.filename, ARGF.read, ARGV]', "", %w[first empty last])
  compare.call('p ARGF.each_line(chomp: true).map { |l| [ARGF.filename, ARGF.lineno, l] }',
               "between\n", %w[first - last])
  compare.call('p $stdin.readlines("--", chomp: true)', "foo--bar--baz--")
  compare.call('p [gets.bytesize, $_.bytes.last, ARGF.gets, ARGF.gets, $.]', "x" * 97001 + "\nlast\n")
  compare.call('buf = +"initial"; p [STDIN.read(7, buf).equal?(buf), buf.bytes, STDIN.read.bytesize, STDIN.eof?]',
               (0..255).to_a.pack("C*") * 1025)
  compare.call('p IO.copy_stream(STDIN, "out"); p [File.size("out"), File.binread("out").bytes.sum]',
               "\0\xFF\n".b * 32769)
  compare.call('File.open("first", "rb") { |f| f.read(1); p [IO.copy_stream(f, "out", 5, 2), f.pos, f.closed?, File.read("out")] }')
  compare.call('File.open("first", "rb") { |f| p [IO.copy_stream(f, "out", 7), f.pos, f.closed?, File.read("out")] }')
  compare.call(<<~'RUBY')
    IO.pipe do |r, w|
      require "io/nonblock"
      r.nonblock = false
      w.nonblock = false
      p [r.read_nonblock(1, exception: false), r.nonblock?]
      p [w.write_nonblock("x"), w.nonblock?, r.read(1)]
    end
  RUBY
  compare.call(<<~'RUBY')
    result = IO.pipe do |r,w|
      p [r.class, w.class, r.external_encoding, r.internal_encoding, w.external_encoding, w.sync]
      w.write("Hi\nthere\n")
      w.close
      p r.gets
      p r.read(2)
      p r.read
      p [r.eof?,r.read(1)]
      [r,w]
    end
    p result.map(&:closed?)
  RUBY
  compare.call(<<~'RUBY')
    r,w = IO.pipe
    r.close
    begin
      w.write("boom")
    rescue => e
      p e.class
    end
    w.close
    IO.pipe do |a,b|
      p [a.fileno>2,b.fileno>2,a.stat.pipe?,b.stat.pipe?]
      begin
        a.rewind
      rescue => e
        p e.class
      end
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      t = Thread.new do
        w.write("ab"*200000)
        w.close
      end
      p r.read == "ab"*200000
      t.join
    end
  RUBY
  compare.call(<<~'RUBY')
    r,w = IO.pipe
    t = Thread.new { r.gets }
    w.puts "hello"
    p t.value
    r.close
    w.close
  RUBY
  compare.call(<<~'RUBY')
    r,w=IO.pipe
    t=Thread.new do
      Thread.pass until Thread.main.status == "sleep"
      w.write("x")
    end
    p IO.select([r], [], [], 0.2) == [[r], [], []]
    p r.gets(1)
    t.join
    w.close
    r.close
  RUBY
  compare.call(<<~'RUBY')
    r,w=IO.pipe
    t=Thread.new { p r.wait_readable(0.5)==r; p r.gets }
    Thread.pass
    w.puts("ruby")
    w.close
    t.join
    r.close
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      begin
        r.read_nonblock(1)
      rescue IO::WaitReadable => e
        p e.is_a?(Errno::EAGAIN)
      end
      data = "f" * 16384
      size = 0
      loop do
        n = w.write_nonblock(data, exception:false)
        break if n == :wait_writable
        size += n
      end
      p size > 0
      w.close
      p r.read.bytesize == size
    end
  RUBY
  compare.call(<<~'RUBY')
    File.binwrite("inp", "caf\xe9\n")
    Encoding.default_internal = Encoding::UTF_8
    f = File.open("inp","r:ISO-8859-1")
    p [f.external_encoding.name, f.internal_encoding&.name, f.gets.bytes]
    f.rewind
    p [f.read(1).encoding.name, f.getc.encoding.name]
    f.rewind
    p f.read.bytes
    f.rewind
    f.set_encoding(Encoding::ISO_8859_1, "-")
    p [f.internal_encoding&.name, f.gets.bytes]
    f.rewind
    f.set_encoding("ISO-8859-1:UTF-8")
    p [f.internal_encoding&.name, f.gets.bytes]
    f.close
    IO.pipe("ISO-8859-1", "UTF-8") do |r,w|
      w.binmode
      w.write("caf\xe9".b)
      w.close
      p r.read.bytes
    end
  RUBY
  compare.call(<<~'RUBY')
    {"UTF-8" => "efbbbf", "UTF-16LE" => "fffe", "UTF-16BE" => "feff",
     "UTF-32LE" => "fffe0000", "UTF-32BE" => "0000feff"}.each do |label, prefix|
      File.binwrite("bom", [prefix].pack("H*") + "test")
      File.open("bom", "rb") do |file|
        p [label, file.set_encoding_by_bom.name, file.pos, file.read.b]
      end
    end
  RUBY
  compare.call(<<~'RUBY')
    fd=IO.sysopen("f","w+")
    GC.start
    f=IO.new(fd, autoclose: false)
    p [f.class, f.fileno == fd, f.autoclose?, f.write("abcdef")]
    f.flush
    f.close
    GC.start
    IO.open(fd) do |other|
      other.rewind
      p [other.autoclose?, other.read, other.pos]
    end
    begin
      IO.new(fd)
    rescue => e
      p e.class
    end
  RUBY
  compare.call(<<~'RUBY')
    f=File.open("f","w+")
    f.write("test")
    f.flush
    fd = f.fileno
    f.autoclose = false
    p f.autoclose?
    f.close
    GC.start
    File.for_fd(fd).tap do |io|
      io.rewind
      p [io.read, io.autoclose?]
      io.close
    end
  RUBY
  compare.call(<<~'RUBY')
    r,w=IO.pipe
    id=r.fileno
    r.autoclose=false
    r.close
    w.puts "ruby"
    w.close
    IO.open(id) { |q| p q.read }
  RUBY
  compare.call(<<~'RUBY')
    class Stream < IO
      attr_reader :custom
      def initialize(fd)
        @custom = :yes
        super(fd)
      end
    end
    fd=IO.sysopen("f","w+")
    Stream.open(fd) do |stream|
      p [stream.custom,stream.is_a?(IO),stream.write("ok")]
      stream.rewind
      p stream.read
    end
  RUBY
  compare.call(<<~'RUBY')
    p IO.respond_to?(:select)
    def IO.select(*args); :user; end
    IO.pipe do |r,w|
      p IO.select(nil, nil, nil, 0)
    end
  RUBY
  compare.call(<<~'RUBY')
    require "io/wait"
    r,w=IO.pipe
    class IO
      class << self
        undef select
      end
      undef wait
    end
    begin; p IO.select([],[],[],0); rescue Exception => e; p e.class; end
    begin; p r.wait(0); rescue Exception => e; p e.class; end
  RUBY
  compare.call(<<~'RUBY')
    r,w=IO.pipe
    def w.desc; :w; end
    t=Thread.new {w.write("x"*200000);w.close}
    p [w.desc,r.read.bytesize];t.join
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r, w|
      p r.inspect == "#<IO:fd #{r.fileno}>"
      w.close
      p w.inspect
    end
    p IO.select([], [STDOUT], nil, 0)
  RUBY
  compare.call(<<~'RUBY')
    opts = Object.new
    def opts.to_hash
      GC.start
      { mode: "w+", encoding: "UTF-8", autoclose: true }
    end
    fd = IO.sysopen("with_opts", "w+")
    IO.open(fd, **opts) do |io|
      io.write("ready")
      io.rewind
      p [io.external_encoding.name, io.read]
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r, w|
      w.write("prefix\r\n")
      t = Thread.new { line = r.gets("\r\n\r\n"); [line, $_, r.lineno] }
      Thread.pass until t.stop?
      GC.start
      w.write("\r\nend\r\n\r\n")
      w.close
      p [t.value, r.read(7)]
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      t = Thread.new { r.readlines("--", chomp: true) }
      Thread.pass until t.stop?
      w.write("x" * 65000 + "-")
      w.write("-déjà--tail")
      w.close
      p t.value.map { |s| [s.bytesize, s[-4..]] }
      p [r.lineno, r.gets, $_]
      begin
        r.readline
      rescue EOFError => e
        p e.class
      end
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      t = Thread.new do
        a = []
        x = r.each_line(chomp: true) { |line| a << line }
        [a, x.equal?(r)]
      end
      Thread.pass until t.stop?
      w.write("one\ntwo\r\nthree")
      w.close
      p t.value
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      sep = Object.new
      def sep.to_str
        @calls = (@calls || 0) + 1
        raise "second conversion" if @calls > 1
        "~~"
      end
      w.write("part~")
      t = Thread.new { r.readline(sep, chomp: true) }
      Thread.pass until t.stop?
      w.write("~rest")
      w.close
      p [t.value, r.read]
    end
  RUBY
  compare.call(<<~'RUBY')
    IO.pipe do |r,w|
      w.write("\xE7".b)
      t = Thread.new { r.gets(1) }
      Thread.pass until t.stop?
      w.write("\x8C\xAB and more".b)
      w.close
      p [t.value.bytes,r.read]
    end
  RUBY
  attempt = 'File.open("first") { |f| p [f.flock(File::LOCK_SH | File::LOCK_NB), f.flock(File::LOCK_UN)] }'
  File.open(File.join(dir, "first")) do |lock|
    lock.flock(File::LOCK_EX)
    compare.call(attempt)
    lock.flock(File::LOCK_SH)
    compare.call(attempt)
  end
  compare.call(attempt)

  # A stream bound to a closed owner must never operate on a recycled
  # descriptor. This is a VM ownership rule, independent of CRuby behavior.
  stale = <<~'RUBY'
    fd = IO.sysopen("old", "w+")
    f = IO.new(fd)
    old = IO.new(fd, autoclose: false)
    f.close
    GC.start
    File.open("new", "w+") do |active|
      begin
        old.write("wrong")
        raise "stale descriptor reused"
      rescue IOError, Errno::EBADF
      end
      old.close
      active.write("right")
      active.rewind
      p active.read
    end
  RUBY
  out, err, status = Open3.capture3("timeout", "10s", engine, "-e", stale, chdir: dir)
  abort "stale descriptor check failed: #{err}" unless status.success? && out == %Q{"right"\n}
end
puts "#{checks} native comparisons and the stale descriptor check passed"
