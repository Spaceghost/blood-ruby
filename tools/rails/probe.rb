# frozen_string_literal: true

# Runs in the isolated Redmine container. Only the driver uses CRuby stdlib.
require "digest"
require "json"
require "open3"
require "rbconfig"

BIN = ENV.fetch("BR", "/blood-ruby/blood-ruby")
HOME_DIR = "/opt/gems/ruby/#{RbConfig::CONFIG.fetch("ruby_version")}"
AS = "#{HOME_DIR}/gems/activesupport-7.2.4/lib"
RAILS = "#{HOME_DIR}/gems/railties-7.2.4/lib"
# CRuby runs with RubyGems disabled. Give both interpreters the same
# dependencies explicitly. The independent load probe checks gem activation.
INFLECTION_LIBS = Dir["#{HOME_DIR}/gems/{i18n-*,concurrent-ruby-*,tzinfo-*}/lib",
                      "#{HOME_DIR}/gems/concurrent-ruby-*/lib/concurrent-ruby"].sort.freeze
RUBY = [RbConfig.ruby, "--disable-gems"].freeze
BLOOD = [BIN].freeze
PREVIOUS = ENV["BR_PREVIOUS"]
GEMS = { "GEM_HOME" => HOME_DIR, "GEM_PATH" => HOME_DIR }.freeze
VM_GEMS = { "GEM_HOME" => ENV.fetch("VM_GEMS"), "GEM_PATH" => HOME_DIR }.freeze
LOCAL_GEMS = VM_GEMS.merge("GEM_PATH" => ENV.fetch("VM_GEMS")).freeze
ADAPTER = [BIN, "-rblood-ruby-activesupport"].freeze
ROUNDS = Integer(ENV.fetch("DIRECT_ROUNDS", "9"))
WORKLOAD = File.join(__dir__, "workload.rb")
# Older Blood Ruby versions lack a CPU clock. Read the same kernel
# counter on every VM, once per warm series. Some kernels omit it.
CPU_TIMING = File.readable?("/proc/self/schedstat") && File.read("/proc/self/schedstat").to_i > 0
CPU_FLAGS = (CPU_TIMING ? ["cpu"] : []).freeze

def finish_warm_series(lines, readings)
  if CPU_TIMING
    match = /\Acpu (\d+)\s*\z/.match(lines.pop.to_s)
    raise "missing CPU time" unless match && match[1].to_i.positive?
    readings << Integer(match[1], 10)
  end
  samples = lines.map { |line| Integer(line, 10) }
  raise "incomplete hot samples" unless samples.size == ROUNDS && samples.all?(&:positive?)
  samples
end

def elapsed
  Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
end

def syntax(root, dirs)
  paths = dirs.flat_map { |dir| Dir.glob("#{root}/#{dir}/**/*.rb") }.sort
  raise "missing corpus: #{root}" if paths.empty?
  invalid = []
  rejected = {}
  paths.each do |path|
    short = path.delete_prefix("#{root}/").delete_prefix("./")
    _, error, status = Open3.capture3(*RUBY, "-c", path)
    unless status.success?
      raise "reference failed: #{error}" unless error.match?(/syntax|parse error/i)
      invalid << short
      next
    end
    _, error, status = Open3.capture3("timeout", "5", BIN, "-c", path)
    next if status.success?
    raise "interpreter crashed or timed out on #{path}" if status.signaled? || status.exitstatus > 2
    rejected[short] = error.lines.first.to_s.strip.delete_prefix("#{root}/").slice(0, 300)
  end
  total = paths.size - invalid.size
  { files: paths.size, non_ruby: invalid, ruby: total, blood_ruby: total - rejected.size, rejected: rejected }
end

# Avoid process startup in the hot loop. For one-shot runs include process
# creation, loading the original libraries, one result and process exit.
def direct(name, loops)
  paths = ["-Ilib", "-I#{AS}"]
  paths.concat(INFLECTION_LIBS.map { |lib| "-I#{lib}" }) if name == "inflector"
  results = { iterations: loops, processes: {}, output: nil }
  runners = { "ruby" => RUBY }
  runners["previous"] = [PREVIOUS] if PREVIOUS
  runners["blood-ruby"] = BLOOD
  runners["blood-ruby+adapter"] = ADAPTER if %w[inflector text keys].include?(name)
  runners.each_key { |key| results[:processes][key] = { process_ns: [], loops_ns: [], cpu_ns: [] } }
  expected = nil
  (ROUNDS + 1).times do |i|
    keys = runners.keys
    keys.reverse! if i.odd?
    keys.each do |key|
      argv = [*runners.fetch(key), *paths, WORKLOAD, name]
      start = elapsed
      out, err, status = Open3.capture3(VM_GEMS, *argv, "0", "0")
      ns = elapsed - start
      raise "#{key} failed #{name}: #{err}" unless status.success? && !out.empty?
      expected ||= out
      raise "#{key} output mismatch for #{name}: #{out.inspect}" unless out == expected
      results[:processes][key][:process_ns] << ns if i.positive?
    end
  end
  # Each new process performs its own warmup. Reverse each pair of
  # sweeps and change the starting runner for the second pair.
  keys = runners.keys
  rotated = keys.rotate(keys.length / 2)
  results[:warm_order] = [keys, keys.reverse, rotated, rotated.reverse]
  results[:warm_order].each do |order|
    order.each do |key|
      out, err, status = Open3.capture3(VM_GEMS, *runners.fetch(key), *paths, WORKLOAD, name, ROUNDS.to_s, loops.to_s, *CPU_FLAGS)
      lines = out.lines
      raise "#{key} failed #{name}: #{err}" unless status.success? && lines.shift == expected
      run = results[:processes][key]
      run[:loops_ns].concat(finish_warm_series(lines, run[:cpu_ns]))
    end
  end
  results[:output] = expected.strip
  results
end

# The 0.12 release was the first to run this endpoint. Record its extra
# preloads and compare the same requests with the current default startup.
def controller(previous, database: false)
  runners = { "ruby" => database ? [RbConfig.ruby] : %w[bundle exec ruby] }
  script = database ? "open_issues.rb" : "controller.rb"
  flags = database ? [] : ["-rrails"]
  prior_flags = []
  if previous
    release = previous.fetch(:version).split.fetch(1).split(".").first(2).map(&:to_i)
    if (release <=> [0, 12]) >= 0
      prior_flags = %w[rubygems monitor blood_ruby/concurrent_map] if release == [0, 12]
      runners["previous"] = [PREVIOUS, *prior_flags.map { |path| "-r#{path}" }]
    end
  end
  runners["blood-ruby"] = BLOOD
  keys = runners.keys
  orders = keys.size == 3 ? keys.permutation.to_a : [keys, keys.reverse, keys.reverse, keys]
  count = database ? 32 : 128
  result = { iterations: count, rounds: ROUNDS, warm_order: orders, blood_preloads: [], previous_preloads: prior_flags,
             warmup: 16, processes: {}, cpu_ns: {}, output: nil }
  orders.each do |order|
    order.each do |key|
      argv = [*runners.fetch(key), *flags, File.join(__dir__, script), ROUNDS.to_s, count.to_s, *CPU_FLAGS]
      out, err, status = Open3.capture3(GEMS, "timeout", "120", *argv)
      raise "#{key} controller failed: #{err}" unless status.success?
      lines = out.lines
      answer = lines.shift&.strip
      result[:output] ||= answer
      raise "#{key} controller output mismatch" unless answer && !answer.empty? && answer == result[:output]
      samples = finish_warm_series(lines, result[:cpu_ns][key] ||= [])
      (result[:processes][key] ||= []) << samples
    end
  end
  result
end

def database_test(script)
  library = {}
  lines = nil
  { "ruby" => RbConfig.ruby, "blood-ruby" => BIN }.each do |key, engine|
    out, err, status = Open3.capture3(GEMS, "timeout", "120", engine, File.join(__dir__, script))
    raise "#{key} #{script} failed: #{err}" unless status.success?
    rows = out.lines(chomp: true)
    if script == "sqlite.rb"
      gem, lib = rows.shift.to_s.split
      raise "unexpected sqlite3 versions" unless gem == "2.5.0" && lib&.match?(/\A3\.\d+\.\d+/)
      library[key] = { gem: gem, sqlite: lib }
    end
    raise "missing #{script} output" if rows.empty?
    lines ||= rows
    raise "#{script} output mismatch\n#{lines.inspect}\n#{rows.inspect}" unless rows == lines
  end
  { library: library, rows: lines }
end

def inflections
  names = Dir["app/models/**/*.rb"].map { |s| s.delete_prefix("app/models/").delete_suffix(".rb") }
  names += Dir["test/fixtures/*.yml"].map { |s| File.basename(s, ".yml") }
  names = names.uniq.sort
  names += names.map { |s| s.split("/").map { |part| part.split("_").map(&:capitalize).join }.join("::") }
  raise "no inflector inputs" if names.empty?
  manifest = "/out/names.txt"
  File.write(manifest, names.join("\n") + "\n")
  paths = [AS, *INFLECTION_LIBS].map { |path| "-I#{path}" }
  outputs = [RUBY, BLOOD, ADAPTER].map do |runner|
    mode = runner == ADAPTER ? "adapter" : "stock"
    out, err, status = Open3.capture3(VM_GEMS, "timeout", "60", *runner, *paths,
                                      File.join(__dir__, "inflections.rb"), manifest, mode)
    raise "#{runner.first} #{mode} inflections failed: #{err}" unless status.success? && !out.empty?
    out
  end
  raise "inflector output differs" unless outputs.uniq.length == 1
  count = outputs.first.lines.length
  raise "incomplete naming results" unless count == names.size * 13
  { inputs: names.size, comparisons: count, modes: %w[stock adapter], inputs_sha256: Digest::SHA256.file(manifest).hexdigest,
    output_sha256: Digest::SHA256.hexdigest(outputs.first) }
end

def locales
  files = Dir["config/locales/*.yml"].sort
  raise "no locale files" if files.empty?
  outputs = [RUBY, BLOOD].map do |runner|
    out, err, status = Open3.capture3(GEMS, "timeout", "90", *runner, File.join(__dir__, "locales.rb"))
    raise "#{runner.first} locales failed: #{err}" unless status.success? && !out.empty?
    out
  end
  records = outputs.first.lines
  unless outputs.first == outputs.last
    actual = outputs.last.lines
    i = records.each_index.find { |index| records[index] != actual[index] } || records.size
    path = records[0..i].reverse.find { |r| r.start_with?("file ") }
    raise "locale output differs at record #{i + 1} in #{path.to_s.strip}"
  end
  raise "incomplete locale output" unless records.grep(/^file /).map(&:split).map(&:last) == files
  keys = records.grep(/^map /).sum { |record| record.split.last.to_i }
  scalars = records.size - records.grep(/^(map|array|file) /).size
  { files: files.size, keys: keys, values: scalars - keys, records: records.size,
    output_sha256: Digest::SHA256.hexdigest(outputs.first) }
end

def decimal
  script = File.join(__dir__, "decimal.rb")
  expected, err, ok = Open3.capture3("timeout", "30", "bundle", "exec", "ruby", script)
  raise "stock decimal check failed: #{err}" unless ok.success?
  [GEMS, LOCAL_GEMS].each do |env|
    actual, err, ok = Open3.capture3(env, "timeout", "30", BIN, script)
    raise "VM decimal check failed: #{err}" unless ok.success?
    raise "decimal output differs from CRuby" unless expected == actual
  end
  version, *rows = expected.lines(chomp: true)
  raise "incomplete decimal output" unless rows.size == 11 && version == "4.1.4"
  { version: version, rows: rows.size, output_sha256: Digest::SHA256.hexdigest(expected) }
end

def installed_adapter
  env = LOCAL_GEMS
  archives = %w[bigdecimal-4.1.4 cgi-0.5.2 erb-6.1.0 concurrent-ruby-1.3.8 tzinfo-2.0.6 i18n-1.14.8 activesupport-7.2.4]
  gems = archives.map { |name| "#{HOME_DIR}/cache/#{name}.gem" }
  _, err, ok = Open3.capture3(env, "timeout", "60", BIN, "gem", "install", "--local", "--ignore-dependencies", *gems)
  raise "probe gem install failed (#{ok}): #{err}" unless ok.success?

  script = File.join(__dir__, "vm-adapter.rb")
  reference, err, ok = Open3.capture3("timeout", "60", "bundle", "exec", "ruby", script, "stock")
  raise "stock ActiveSupport failed (#{ok}, #{reference.lines.size} observations): #{err}" unless ok.success? && reference.lines.size == 194
  actual, err, ok = Open3.capture3(env, "timeout", "60", BIN, script, "adapter")
  raise "Blood Ruby adapter failed: #{err}" unless ok.success?
  raise "installed ActiveSupport observations differ" unless reference == actual
  { methods: 31, observations: actual.lines.size, archives: archives, sha256: Digest::SHA256.hexdigest(actual) }
end

def boot(name, require_path, code, blood_preloads: [], blood_env: {})
  ruby, err, status = Open3.capture3("bundle", "exec", "ruby", "-r#{require_path}", "-e", code)
  raise "reference #{name} failed: #{err}" unless status.success? && !ruby.strip.empty?
  out, err, status = Open3.capture3(GEMS.merge(blood_env), "timeout", "60", BIN, *blood_preloads.map { |path| "-r#{path}" }, "-r#{require_path}", "-e", code)
  raise "#{name} crashed or timed out" if status.signaled? || status.exitstatus > 2
  { reference: ruby.strip, match: status.success? && ruby == out, exit: status.exitstatus,
    output: out.strip.slice(0, 300), error: status.success? ? "" : err.lines.last.to_s.strip.delete_prefix("#{HOME_DIR}/gems/").slice(0, 300) }
end

abort "run in Redmine test mode" unless ENV["RAILS_ENV"] == "test" && File.file?("config/environment.rb")
abort "need at least 3 samples" if ROUNDS < 3
$stdout.sync = true
result = {
  ruby: RUBY_DESCRIPTION, binary_sha256: Digest::SHA256.file(BIN).hexdigest,
  parser: {}, load: {}, direct: {}
}
if ARGV == ["--database"]
  abort "missing Redmine test fixtures, run setup" unless File.file?("db/blood_ruby.sqlite3")
  result.delete(:parser)
  result.delete(:load)
  result.delete(:direct)
  result[:sqlite] = database_test("sqlite.rb")
  result[:records] = database_test("records.rb")
  puts "SQLite and in-memory Active Record outputs match"
  result[:issues] = controller(nil, database: true)
  File.write("/out/database.json", JSON.pretty_generate(result))
  puts "Open issues match on #{result[:issues][:warm_order].size * ROUNDS} warm samples per runtime"
  exit
end
if PREVIOUS
  version, err, status = Open3.capture3(PREVIOUS, "--version")
  abort "invalid previous runtime: #{err}" unless status.success? && version.start_with?("blood-ruby ")
  result[:previous] = { version: version.strip, sha256: Digest::SHA256.file(PREVIOUS).hexdigest }
  abort "previous runtime is identical to the current build" if result[:previous][:sha256] == result[:binary_sha256]
end
unless ARGV.include?("--quick")
  # The installed libraries include Rails. Report each corpus independently.
  { redmine: [".", %w[app lib config]], activesupport: [AS, ["."]], railties: [RAILS, ["."]],
    installed_gems: ["#{HOME_DIR}/gems", ["*/lib"]] }.each do |key, (root, dirs)|
    item = syntax(root, dirs)
    result[:parser][key] = item
    puts "#{key} parsed #{item[:blood_ruby]}/#{item[:ruby]}, #{item[:non_ruby].size} reference exclusions"
  end
  result[:load][:active_support] = boot("ActiveSupport", "active_support/all", File.read(File.join(__dir__, "support.rb")))
  result[:load][:rails_stack] = boot("Rails", "rails", File.read(File.join(__dir__, "stack.rb")))
  result[:load][:redmine] = boot("Redmine", "./config/environment", "puts Rails.version")
  result[:load][:redmine_without_map] = boot("Redmine without map adapter", "./config/environment",
                                             "puts Rails.version", blood_env: { "BLOOD_RUBY_CONCURRENT_MAP" => "0" })
  result[:load][:concurrent_map] = boot("concurrent map", "concurrent/map", <<~'RUBY')
    calls = 0
    cache = Concurrent::Map.new do |map, key|
      calls += 1
      map.compute_if_absent(key) { [key] }
    end
    cache[:f] = false
    cache[:n] = nil
    p [cache[:f], cache[:n], cache[:a], cache[:a], calls, cache[:a].equal?(cache[:a]), cache.size]
  RUBY
  result[:load][:rouge] = boot("Rouge", "rouge", <<~'RUBY', blood_preloads: ["./config/boot"])
    puts Rouge.version
    code = "def ruby(name)\n  # 雪\n  puts name if name && name.size > 1\nend\n"
    lex = Rouge::Lexers::Ruby.new
    puts Rouge::Formatters::HTML.new.format(lex.lex(code))
  RUBY
  result[:load][:gzip] = boot("gzip", "active_support/gzip", <<~'RUBY')
    original = "🎯赤\0red" * 1000
    compressed = ActiveSupport::Gzip.compress(original)
    data = ActiveSupport::Gzip.decompress(compressed)
    p [compressed.encoding.name, data.encoding.name, data.bytesize, data.b == original.b]
  RUBY
  result[:load][:inflector] = boot("inflector", "active_support/inflector", 'puts ActiveSupport::Inflector.underscore("HTTPServer")')
  result[:load].each { |key, item| puts "#{key} load: #{item[:match] ? 'pass' : item[:error]}" }
end
result[:locales] = locales
puts "#{result[:locales][:files]} Redmine locale files match on #{result[:locales][:values]} scalar values"
result[:installed] = installed_adapter
result[:decimal] = decimal
puts "BigDecimal #{result[:decimal][:version]} matches on #{result[:decimal][:rows]} result rows in both gem homes"
puts "#{result[:installed][:observations]} stock and installed adapter observations match"
result[:inflections] = inflections
puts "#{result[:inflections][:comparisons]} direct inflector results match with and without adapter"
{ "permissions" => 6400, "diff" => 1600, "text" => 4000, "keys" => 1600, "grouping" => 8000, "concern" => 24_000, "inflector" => 320 }.each do |name, loops|
  data = direct(name, loops)
  result[:direct][name] = data
  puts "#{name} verified across #{ROUNDS} fresh and #{ROUNDS * data[:warm_order].size} warm samples per runtime"
end
result[:controller] = controller(result[:previous])
puts "Rails controller verified across #{result[:controller][:warm_order].size * ROUNDS} warm samples per runtime"
destination = ARGV.include?("--quick") ? "/out/quick.json" : "/out/probe.json"
File.write(destination, JSON.pretty_generate(result))
