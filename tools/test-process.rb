#!/usr/bin/env ruby
# frozen_string_literal: true

# Exercise real pipes, EOF and child exit status, with a fresh process and
# working directory for each Ruby implementation. No external services.
require "open3"
require "rbconfig"
require "tmpdir"

engine = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
abort "build blood-ruby first" unless File.executable?(engine)
checks = 0

compare = lambda do |name, code|
  result = [[RbConfig.ruby, "--disable-gems"], [engine]].map do |cmd|
    Dir.mktmpdir("blood-process-") do |dir|
      env = { "PATH" => "/usr/bin:/bin", "HOME" => dir, "LANG" => "C.UTF-8", "TZ" => "UTC" }
      out, err, status = Open3.capture3(env, "timeout", "--kill-after=2s", "12s", *cmd, "-e", code,
                                        binmode: true, unsetenv_others: true, chdir: dir)
      abort "#{cmd.first} failed #{name} (#{status})\n#{code}\n#{err}" unless status.success?
      out
    end
  end
  abort "#{name}\n#{code}\nCRuby #{result[0].inspect}\nBlood Ruby #{result[1].inspect}" unless result.uniq.size == 1
  checks += 1
end

compare.call("command substitution, interpolation, exit status and coercion", <<~'RUBY')
  who = "ruby"
  out = `printf 'hello %s\\n' #{who}`
  p [out, out.encoding, $?.exitstatus]
  p [%x{printf foo | tr f F}, $?.exitstatus]
  p [`printf ok; exit 3`, $?.exitstatus]
  p [`true`, $?.success?]
  p Kernel.private_method_defined?(:"`")
  obj = Object.new
  def obj.to_str; "printf obj"; end
  p send(:"`", obj)
  begin
    send(:"`", [])
  rescue => e
    p e.class
  end
  begin
    `does-not-exist-br-ctr-13`
  rescue => e
    p [e.class, $?&.exitstatus]
  end
RUBY

compare.call("failed command substitution and popen replace the last child status", <<~'RUBY')
  system("true")
  begin; IO.popen(["nonexistent-test-exec-br-1349"]); rescue => e; p [e.class, $?&.exitstatus]; end
  system("true")
  begin; `not-a-test-one-br-1349`; rescue => e; p [e.class, $?&.exitstatus]; end
  system("true")
  begin; send(:"`", "invalid\0cmd"); rescue => e; p [e.class, $?&.exitstatus]; end
  system("true")
  begin; out = send(:"`", "");p out; rescue => e; p [e.class, $?&.exitstatus]; end
RUBY

compare.call("command substitution drains more than one pipe buffer", <<~'RUBY')
  out = `head -c 160000 /dev/zero`
  p [out.bytesize, out.getbyte(0), out.getbyte(-1), $?.success?]
RUBY

compare.call("literal arguments, EOF and exit status", <<~'RUBY')
  p [Process.last_status, $?]
  io = IO.popen(["/bin/echo", "foo bar", "$HOME", "a;b"])
  pid = io.pid
  p [pid > 0, io.sync, io.external_encoding.name, io.read, io.eof?]
  io.close
  s = $?
  p [s.class.name, s.pid == pid, s.equal?(Process.last_status), s.success?, s.frozen?, s.exitstatus, s.exited?, s.signaled?, s.to_i, s == 0]
RUBY

compare.call("merged stderr and a shell pipeline", <<~'RUBY')
  p IO.popen(["/bin/sh", "-c", "printf a;printf b >&2;exit 7"], err: [:child, :out]) { |io| io.read }
  p [$?.exitstatus, $?.success?, $?.to_i]
  p IO.popen("printf abc | tr a-z A-Z") { |io| io.read }
  p $?.success?
RUBY

compare.call("duplex select and half-close", <<~'RUBY')
  p IO.popen(["/bin/cat"], "r+") { |io|
    a = [io.external_encoding.name, io.sync, IO.select(nil, [io], nil, 0)[1] == [io]]
    io.write("a\nbc")
    io.close_write
    a + [io.gets, io.read]
  }
  p $?.success?
RUBY

compare.call("system and wait2", <<~'RUBY')
  p system("/bin/true")
  p $?.success?
  p system("/bin/false")
  p [Process.last_status.exitstatus, $?.success?]
  p system("/nonexistentbr11")
  p [Process.last_status.exitstatus, $?.success?]
  child = Process.spawn("/bin/sh", "-c", "exit 4")
  pid, s = Process.wait2(child)
  p [pid == child, s.exitstatus, s.success?, s.pid == child, Process.last_status.equal?(s)]
  begin
    Process.wait(child)
  rescue => e
    p e.class
  end
RUBY

compare.call("per-child environment and directory", <<~'RUBY')
  ENV["BR_POP"] = "parent"
  cmd = ["/bin/sh", "-c", "printf %s \x22$BR_POP/$HOME\x22"]
  p IO.popen({"BR_POP" => "child", "HOME" => nil}, cmd, "r") { |io| io.read }
  p ENV["BR_POP"]
  p IO.popen(["/bin/pwd"], chdir: "/tmp") { |io| io.read.strip }
  begin
    IO.popen(["/bin/echo", "hi"]) { |io| io.read; raise "failed" }
  rescue => e
    p [e.class, e.message, $?.success?]
  end
RUBY

compare.call("signal a running child and poll without blocking", <<~'RUBY')
  child = Process.spawn("/bin/sleep", "20")
  begin
    p [Process.wait(child, Process::WNOHANG), $?]
    p Process.kill(:KILL, child)
    p Process.waitpid(child) == child
    child = nil
    p [$?.signaled?, $?.termsig, $?.exitstatus, $?.success?, Signal.signame($?.termsig)]
  ensure
    Process.kill(:KILL, child) if child
  end
RUBY

compare.call("interactive copy_stream including binary data", <<~'RUBY')
  require "rbconfig"
  bin = RbConfig.ruby
  io = IO.popen([bin, "-e", "IO.copy_stream(STDIN, STDOUT)"], "r+b")
  p io.write("HI\n\xff".b)
  p io.read(4).bytes
  io.close_write
  p io.read.bytes
  io.close
  p $?.success?
RUBY

compare.call("reader closure breaks a live writer", <<~'RUBY')
  require "rbconfig"
  bin = RbConfig.ruby
  io = IO.popen([bin, "-e", 'loop { puts "y" } rescue exit(1)'])
  p io.gets
  io.close
  p !$?.success?
RUBY

compare.call("reaping before closing the IO", <<~'RUBY')
  p IO.popen(["/bin/sh", "-c", 'printf "abc"; exit 5']) { |f| f.pid > 0 && f.read }
  p [$?.pid > 0, $?.exitstatus]
  p IO.popen(["/bin/sh", "-c", 'printf "\\377\\000"'], "rb") { |f| f.read.bytes }
  io = IO.popen(["/bin/true"])
  pid = io.pid
  p Process.wait(pid) == pid
  p io.close
  p [io.closed?, $? == 0]
RUBY

compare.call("output and append redirection", <<~'RUBY')
  p IO.popen(["/bin/sh", "-c", "cat > written"], "wb") { |f| f.write("A\n\xff".b) }
  p File.binread("written").bytes
  p system("/bin/sh", "-c", "echo ok; echo bad >&2", out: "combined", err: [:child, :out])
  p File.read("combined")
  child = Process.spawn("/usr/bin/printf", "%s", "words", out: ["combined", "a"])
  p Process.wait(child) == child
  p File.read("combined")
RUBY

compare.call("nonblocking writes and reads", <<~'RUBY')
  IO.popen(["/bin/cat"], "r+") do |io|
    io.write_nonblock("okay")
    io.close_write
    p IO.select([io], nil, nil, 2)[0] == [io]
    p io.read_nonblock(4)
  end
  p [$?.to_i, $?.success?]
  p system("no-such-exe-br", exception: false)
  p [$?.exitstatus, $?.exited?]
RUBY

compare.call("command arrays and custom argv0", <<~'RUBY')
  p IO.popen([{"BR_DICT" => "text"}, "/bin/sh", "-c", "printf %s \"$BR_DICT\""], &:read)
  p IO.popen([["/bin/sh", "named"], "-c", 'printf %s "$0"'], &:read)
  p IO.popen(["/bin/sh", "-c", "echo standard; echo err >&2", err: [:child, :out]], &:read)
RUBY

compare.call("status comparison and formatting", <<~'RUBY')
  p IO.popen(["/usr/bin/printf", "%s", "clean"], "r") { |f| f.read }
  a = $?
  system("true")
  p [$? == a, $? == 0, $? != 0, $? == 1, $? != 1, $? == $?, a.eql?($?)]
  p [$?.inspect.include?("exit 0"), $?.to_s.include?("exit 0")]
RUBY

compare.call("close_others must deliver EOF", <<~'RUBY')
  IO.pipe do |r, w|
    w.close_on_exec = false
    io = IO.popen(["/bin/cat", close_others: true], "w")
    w.close
    p !!IO.select([r], nil, nil, 1)
    io.close
    p r.read(1)
  end
RUBY

compare.call("clear inherited environment", <<~'RUBY')
  p IO.popen(["/bin/sh", "-c", 'printf %s "$FOO:$BAR:${HOME-absent}"', unsetenv_others: true], "r", encoding: "UTF-8") { |io| io.read }
RUBY

compare.call("invalid commands and options", <<~'RUBY')
  begin
    IO.popen(["/bin/true", "\0"])
  rescue => e
    p e.class
  end
  begin
    IO.popen(["/bin/true", unsetenv_others: 1])
  rescue => e
    p e.class
  end
  begin
    IO.popen(["/bin/true", close_others: :oops])
  rescue => e
    p e.class
  end
  begin
    IO.popen(["/missing-popen-br11"])
  rescue => e
    p e.class
  end
RUBY

compare.call("GC while a duplex pipe is active", <<~'RUBY')
  IO.popen(["/bin/cat"], "r+") do |io|
    GC.start
    s = "雪💎\n"
    p [io.write(s), io.gets, io.pid > 0]
    io.close_write
    p io.eof?
  end
  p $?.success?
RUBY

compare.call("waitall with independent exit codes", <<~'RUBY')
  Process.spawn("/bin/sh", "-c", "exit 6")
  Process.spawn("/bin/sh", "-c", "exit 3")
  p Process.waitall.map { |pid, s| [s.pid == pid, s.exitstatus] }.sort_by { |x| x[1] }
  p Process.waitall
RUBY

compare.call("repeated success and spawn failure", <<~'RUBY')
  12.times do
    begin
      IO.popen(["/nonexistent-xyz"], "r+")
    rescue Errno::ENOENT
    end
    IO.popen(["/bin/true"], "r+") { |io| io.close_write; io.read }
  end
  p $?.success?
  p Process.waitall
RUBY

compare.call("thread-local last status", <<~'RUBY')
  system("/bin/false")
  outer = $?
  t = Thread.new do
    p $?
    system("/bin/sleep", "0.05")
    p $?.exitstatus
  end
  t.join
  p [$?.equal?(outer), $?.exitstatus]
RUBY

compare.call("save, redirect and restore the real standard descriptors", <<~'RUBY')
  3.times do |i|
    old_out, old_err = STDOUT.dup, STDERR.dup
    File.open("out", "w+") do |file|
      begin
        STDOUT.reopen(file)
        STDERR.reopen("err", "w")
        GC.start
        STDOUT.write("ruby ")
        STDOUT.flush
        system("/bin/sh", "-c", "echo child; echo fail >&2")
      ensure
        STDOUT.reopen(old_out)
        STDERR.reopen(old_err)
        old_out.close
        old_err.close
      end
      file.rewind
      p [i, file.read, File.read("err"), STDOUT.fileno, STDERR.fileno]
    end
  end
RUBY

compare.call("reopen stdin from a path twice clears buffered input", <<~'RUBY')
  File.write("first", "one\ntwo\n")
  File.write("second", "three\n")
  saved = STDIN.dup
  begin
    STDIN.reopen("first")
    p STDIN.gets
    STDIN.reopen("second")
    p STDIN.read
  ensure
    STDIN.reopen(saved)
    saved.close
  end
RUBY

compare.call("a missing command must not swallow an exception from to_str", <<~'RUBY')
  missing = Object.new
  def missing.to_str
    raise Errno::ENOENT, "from ruby"
  end
  begin
    system(missing)
  rescue Errno::ENOENT => e
    p e.message.include?("from ruby")
  end
  begin
    raise "original"
  rescue
    p [system("missing_command_test_blood"), $!.message, $?.exitstatus]
    p [system(""), $!.message, $?.exitstatus]
  end
RUBY

compare.call("an executable script without a shebang preserves argv", <<~'RUBY')
  File.write("show", 'echo "$0:$1"')
  File.chmod(0755, "show")
  p system("./show", "literal $1;*")
  p IO.popen(["./show", "one two"], &:read)
RUBY

compare.call("waiting lets another thread signal a running child", <<~'RUBY')
  pid = Process.spawn("/bin/sleep", "4")
  worker = Thread.new do
    Thread.pass
    Process.kill("TERM", pid)
  end
  waited, status = Process.waitpid2(pid)
  worker.join
  p [waited == pid, status.signaled?, status.termsig]
RUBY

compare.call("Linux clocks, resolution, time units and coercion", <<~'RUBY')
  names = %w[REALTIME MONOTONIC PROCESS_CPUTIME_ID THREAD_CPUTIME_ID MONOTONIC_RAW REALTIME_COARSE MONOTONIC_COARSE BOOTTIME TAI]
  clocks = names.map { |name| Process.const_get("CLOCK_" + name) }
  p clocks.all? { |id| Process.clock_gettime(id).is_a?(Float) && Process.clock_getres(id) > 0 }
  p clocks.all? { |id| Process.clock_getres(id, :hertz) > 0 && Process.clock_gettime(id, :nanosecond).is_a?(Integer) }
  id = Process::CLOCK_PROCESS_CPUTIME_ID
  start = Process.clock_gettime(id, :nanosecond)
  200.times { |i| i * i }
  p Process.clock_gettime(id, :nanosecond) >= start
  %w[GETTIMEOFDAY_BASED_CLOCK_REALTIME TIME_BASED_CLOCK_REALTIME GETRUSAGE_BASED_CLOCK_PROCESS_CPUTIME_ID
     CLOCK_BASED_CLOCK_PROCESS_CPUTIME_ID TIMES_BASED_CLOCK_PROCESS_CPUTIME_ID TIMES_BASED_CLOCK_MONOTONIC].each do |key|
    p [Process.clock_gettime(key.to_sym) >= 0, Process.clock_getres(key.to_sym, :nanosecond)]
  end
  class ProbeClock
    def to_int
      2
    end
  end
  p Process.clock_gettime(ProbeClock.new).is_a?(Float)
  [[nil], [:bad], [id, :hertz], [id, "second"], [1 << 33]].each do |args|
    begin
      p Process.clock_gettime(*args)
    rescue => e
      p e.class
    end
  end
RUBY

compare.call("per-process CPU times", <<~'RUBY')
  p Process::Tms.members
  p [Process::Tms < Struct, Process.respond_to?(:times)]
  t = Process.times
  p [t.class, t.to_a.length, t.to_a.all? { |v| v.is_a?(Float) && v >= 0.0 }]
  p [t.utime == t[0], t.stime == t[:stime], t.cutime == t[2], t.cstime == t[3]]
  t.utime = 0.25
  p [t.utime, Process.times.equal?(t)]
  begin
    Process.times(0)
  rescue => e
    p e.class
  end
RUBY

# Check the interpreter chosen by the shebang and by each child separately.
# Comparing parent and child alone would also pass if all three chose CRuby.
[[RbConfig.ruby, "ruby"], [engine, "blood-ruby"]].each do |ruby, expected|
  Dir.mktmpdir("blood-path-") do |dir|
    File.symlink(ruby, File.join(dir, "ruby"))
    script = File.join(dir, "launch")
    File.write(script, <<~'RUBY')
      #!/usr/bin/env ruby
      require "rbconfig"
      puts [RUBY_ENGINE, ARGV.fetch(0)].join(" ")
      STDOUT.flush
      exit 2 unless system("ruby", "-e", "puts RUBY_ENGINE")
      exit 3 unless system(RbConfig.ruby, "-e", "puts RUBY_ENGINE")
    RUBY
    File.chmod(0o755, script)
    env = { "PATH" => "#{dir}:/usr/bin:/bin", "HOME" => dir, "LANG" => "C.UTF-8" }
    out, err, status = Open3.capture3(env, "timeout", "--kill-after=2s", "12s", script, "Issue #42",
                                      unsetenv_others: true, chdir: dir)
    next if status.success? && out.lines(chomp: true) == ["#{expected} Issue #42", expected, expected]
    abort "scoped PATH failed for #{ruby} (#{status})\n#{out}\n#{err}"
  end
end
checks += 1

puts "#{checks} native subprocess comparisons passed"
