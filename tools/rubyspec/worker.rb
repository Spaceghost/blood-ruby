# frozen_string_literal: true

# The supervisor runs on the container's CRuby, outside the tested VM.
# Run one unmodified spec file per VM so a parse error or exit in one
# file never hides the rest of a suite. All output stays on tmpfs.
require "json"
require "tmpdir"

CONTROL = %w[pass pass fail fail pass fail fail pass pass fail pass fail error fail skip pass pass
             pass fail skip error].freeze
CONTROL_COUNTS = ([1, 3] + [1] * 10 + [0, 0, 0, 1, 1, 2, 2, 0, 1]).freeze
PREFIX = "BLOOD_RUBYSPEC_RESULT "
TIMEOUT = Integer(ENV.fetch("SPEC_TIMEOUT"))
JOBS = Integer(ENV.fetch("SPEC_JOBS"))
$stdout.sync = true

def shortened(message)
  message.to_s.b.byteslice(0, 400).force_encoding("UTF-8").scrub.strip
end

def read_report(out, err, status, engine)
  if status.signaled?
    return { status: "signal", signal: status.termsig, detail: shortened(err) }
  end
  lines = out.lines.select { |line| line.start_with?(PREFIX) }
  if lines.length != 1
    return { status: "runner", code: status.exitstatus, detail: shortened(err.empty? ? out : err) }
  end
  data = JSON.parse(lines.first.delete_prefix(PREFIX))
  vm, version, runtime, mspec, code, skips, rows, errors = data
  complete = data.is_a?(Array) && data.size == 8 && vm == engine &&
    [version, runtime, mspec].all? { |v| v.is_a?(String) && !v.empty? } &&
    status.exitstatus == code && [0, 1].include?(code) && skips.is_a?(Integer) && skips >= 0 &&
    errors.is_a?(Array) && errors.all? { |e| e.is_a?(Array) && e.size == 2 && e.last.is_a?(String) } &&
    rows.is_a?(Array) && rows.all? do |item|
      next false unless item.is_a?(Array) && item.size == 4
      name, verdict, count, info = item
      name.is_a?(String) && %w[pass fail error skip].include?(verdict) &&
        count.is_a?(Integer) && count >= 0 && (verdict != "pass" || count > 0) && info.is_a?(String)
    end
  unless complete
    return { status: "runner", code: status.exitstatus, detail: shortened("inconsistent event stream. #{err}") }
  end
  failed = !errors.empty? || rows.any? { |row| %w[fail error].include?(row[1]) }
  if failed != (code == 1)
    return { status: "runner", code: code, detail: "MSpec exit code disagrees with recorded events" }
  end
  { status: errors.empty? ? "complete" : "load_error", version: version, runtime: runtime, mspec: mspec,
    skips: skips, examples: rows, errors: errors }
rescue JSON::ParserError => e
  { status: "runner", detail: shortened(e.message) }
end

def run_one(engine, file)
  bin = engine == "ruby" ? RbConfig.ruby : "/blood-ruby"
  Dir.mktmpdir("ruby-spec-") do |dir|
    env = {
      "PATH" => "/usr/local/bin:/usr/bin:/bin", "HOME" => dir, "TMPDIR" => dir,
      "PWD" => dir, "LANG" => "C.UTF-8", "TZ" => "UTC", "SPEC_TEMP_DIR" => "#{dir}/scratch",
      "MSPEC_RUNNER" => "1", "RUBY_EXE" => bin
    }
    stdout = "#{dir}/stdout.log"
    stderr = "#{dir}/stderr.log"
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    pid = Process.spawn(env, bin, "-I/mspec/lib", "/harness/runner.rb", file,
                        chdir: dir, unsetenv_others: true, pgroup: true, in: File::NULL,
                        out: stdout, err: stderr, rlimit_core: 0, rlimit_as: 1536 * 1024 * 1024,
                        rlimit_fsize: 4 * 1024 * 1024, rlimit_cpu: TIMEOUT)
    status = nil
    begin
      loop do
        _, status = Process.waitpid2(pid, Process::WNOHANG)
        break if status
        break if Process.clock_gettime(Process::CLOCK_MONOTONIC) - started >= TIMEOUT
        sleep 0.015
      end
    ensure
      begin
        Process.kill("KILL", -pid)
      rescue Errno::ESRCH
      end
      Process.waitpid(pid) unless status
    end
    return { status: "timeout" } unless status
    return read_report(File.binread(stdout), File.binread(stderr), status, engine)
  end
rescue SystemCallError => e
  { status: "runner", detail: shortened(e.message) }
end

engines = ARGV
engines.each do |engine|
  result = run_one(engine, "/harness/control.rb")
  unless result[:status] == "complete" && result[:skips] == 1 &&
         result[:examples].map { |item| item[1] } == CONTROL &&
         result[:examples].map { |item| item[2] } == CONTROL_COUNTS
    abort "#{engine} failed the runner control. #{result.inspect[0, 2400]}"
  end
  warn "#{engine} passed all #{CONTROL.size} reporter controls"
end

queue = Queue.new
STDIN.each_line do |line|
  file = line.chomp
  engines.each { |engine| queue << [engine, file] }
end
queue.close
output = Mutex.new
Array.new(JOBS) do
  Thread.new do
    while (task = queue.pop)
      engine, file = task
      result = run_one(engine, "/spec/#{file}")
      line = JSON.generate([engine, file, result])
      output.synchronize { STDOUT.puts(line) }
    end
  end
end.each(&:value)
