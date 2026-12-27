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
      out, err, status = Open3.capture3(*cmd, "-e", code, *args, chdir: dir,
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
  attempt = 'File.open("first") { |f| p [f.flock(File::LOCK_SH | File::LOCK_NB), f.flock(File::LOCK_UN)] }'
  File.open(File.join(dir, "first")) do |lock|
    lock.flock(File::LOCK_EX)
    compare.call(attempt)
    lock.flock(File::LOCK_SH)
    compare.call(attempt)
  end
  compare.call(attempt)
end
puts "#{checks} native pipe, file list, copying and lock comparisons passed"
