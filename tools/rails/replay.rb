# frozen_string_literal: true

# Time the inflector inputs observed during a separate, untimed boot + request
# pass. Each variant runs in its own process. Retain duplicates and input order.
require "json"
require "digest"
require "active_support/inflector"
mode, source, destination = ARGV
require_relative "activate" if mode == "adapter"
abort "unknown mode" unless %w[stock adapter].include?(mode)

def replay(name, calls)
  if name == "underscore"
    calls.each { |word| ActiveSupport::Inflector.underscore(word) }
  else
    calls.each { |word, upper| ActiveSupport::Inflector.camelize(word, upper) }
  end
end
results = {}
JSON.parse(File.read(source)).each do |name, calls|
  raise "empty trace" if calls.empty?
  outputs = calls.map { |args| ActiveSupport::Inflector.public_send(name, *args) }
  repeats = (20_000.0 / calls.size).ceil
  2.times { replay(name, calls) }
  ns, allocations = [], []
  7.times do
    count = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    repeats.times { replay(name, calls) }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
    objects = GC.stat(:total_allocated_objects) - count
    ns << elapsed
    allocations << objects
  end
  results[name] = {
    calls: calls.size, unique: calls.uniq.size, repeats: repeats,
    inputs_sha256: Digest::SHA256.hexdigest(JSON.generate(calls)),
    outputs_sha256: Digest::SHA256.hexdigest(JSON.generate(outputs)),
    ns: ns, allocations: allocations
  }
end
File.write(destination, JSON.pretty_generate(results))
