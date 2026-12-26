# frozen_string_literal: true

# Run with one interpreter per process. Output is bytes and elapsed seconds.
iterations = Integer(ARGV.fetch(0, "4000"))
chunk = "abc\x81".b
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
buffer = +"".b
iterations.times { buffer << chunk << 255 }
total = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
raise "bytes changed" unless buffer == ("abc\x81\xff".b * iterations)
puts [buffer.bytesize, total].join(" ")
