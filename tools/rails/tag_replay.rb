# frozen_string_literal: true

# Capture an unmodified render in memory. Keep objects and their encodings,
# never serialize a request, attribute value, session, or view context.
module TagReplay
  module_function

  def signature(value)
    value && [value.class.name, value.encoding.name, value.frozen?, value.html_safe?, value.b]
  end

  def outputs(rows)
    rows.map { |builder, options, escape| signature(builder.tag_options(options, escape)) }
  end

  def replay(rows)
    rows.each { |builder, options, escape| builder.tag_options(options, escape) }
  end

  def run
    helper = ActionView::Helpers::TagHelper
    klass = helper::TagBuilder
    rows = []
    expected = []
    trace = TracePoint.new(:return) do |event|
      next unless event.method_id == :tag_options && event.defined_class == klass
      frame = event.binding
      rows << [event.self, frame.local_variable_get(:options), frame.local_variable_get(:escape)]
      expected << signature(event.return_value)
    end
    trace.enable { yield }
    raise "missing Action View inputs" if rows.empty?
    raise "unstable Action View inputs" unless outputs(rows) == expected

    require "blood_ruby/active_support"
    adapter = BloodRuby::ActiveSupport
    hits = rows.count do |builder, opts, escape|
      escape && !BloodRuby::Inflector.tag_attributes(builder, klass, opts, helper::TAG_TYPES).nil?
    end
    repeats = (20_000.0 / rows.size).ceil
    runs = %w[stock tags adapter].to_h { |name| [name, { ns: [], allocations: [] }] }
    # Keep the exact same values and view instances. Balance the position
    # of each method selection across all six orders, outside the timer.
    runs.keys.permutation.each do |order|
      order.each do |name|
        case name
        when "stock" then adapter.disable!
        when "tags" then adapter.install!(:tag_options)
        when "adapter" then adapter.install!
        end
        active = klass.instance_method(:tag_options).owner == adapter::FastTags
        raise "unexpected method for #{name}" unless active == (name != "stock")
        raise "changed output before #{name}" unless outputs(rows) == expected
        2.times { replay(rows) }
        before = GC.stat(:total_allocated_objects)
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
        repeats.times { replay(rows) }
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
        objects = GC.stat(:total_allocated_objects) - before
        runs[name][:ns] << elapsed
        runs[name][:allocations] << objects
        raise "changed output after #{name}" unless outputs(rows) == expected
      end
    end
    { calls: rows.size, hits: hits, repeats: repeats, runs: runs }
  ensure
    adapter&.disable!
  end
end
