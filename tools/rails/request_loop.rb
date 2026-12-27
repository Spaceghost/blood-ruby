# frozen_string_literal: true

# Each endpoint supplies its own `serve` function and verifies the expected
# response before timing. Every request gets a new Rack environment.
def time_requests(expected)
  p expected
  rounds, count = ARGV.map(&:to_i)
  if rounds && rounds > 0
    16.times { raise "warmup changed response" unless serve == expected }
    samples = []
    cpu = File.read("/proc/self/schedstat").to_i if ARGV[2] == "cpu"
    rounds.times do
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
      count.times { raise "response changed" unless serve == expected }
      samples << (Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start)
    end
    cpu = File.read("/proc/self/schedstat").to_i - cpu if cpu
    samples.each { |ns| puts ns }
    puts "cpu #{cpu}" if cpu
  end
end
