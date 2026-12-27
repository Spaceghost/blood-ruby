# frozen_string_literal: true

# Compare bytes, encodings, exceptions and conversion order with the
# installed ActiveSupport. Rails 8.1 changed how nil parameters serialize.
require "active_support/core_ext/object/to_query"
require "active_support/core_ext/hash/indifferent_access"
require "blood_ruby/active_support"

adapter = BloodRuby::ActiveSupport
unless adapter::METHODS.include?(:to_query)
  abort "unexpected to_query override" if adapter.enabled?(:to_query)
  puts "Using the original to_query"
  exit
end

def observe_query(object, args)
  result = object.to_query(*args)
  [result.b, result.encoding, result.class, result.frozen?]
rescue StandardError => error
  [error.class, error.message]
end

def sample(rng, data, level)
  return data.sample(random: rng) if level.zero? || rng.rand(4).zero?
  if rng.rand(3).zero?
    Array.new(rng.rand(0..4)) { sample(rng, data, level - 1) }
  else
    result = {}
    rng.rand(0..6).times do
      key = [:type, "priority", "status[open]", :z, :b, "ä\u0000", "tags[]", "a +#", 4].sample(random: rng)
      result[key] = sample(rng, data, level - 1)
    end
    result
  end
end

rng = Random.new(45823)
strings = [+"", "abc", "id[]", "name[part]", "a+b = 50%", "変更\t発生", (0..255).to_a.pack("C*"),
           "\xFF", "\xFF".b, "☃".encode("UTF-16BE"), "é".encode("ISO-8859-1"),
           "א" * 110, "\n" * 256, "/" * 260, "key" * 512, "x".encode("US-ASCII")]
values = strings + [:name, :雪, true, false, nil, 12, -1, 1.25, 2**90]
samples = []
strings.each { |key| values.each { |value| samples << [value, [key]] } }
%w[UTF-8 US-ASCII ASCII-8BIT ISO-8859-1].product(%w[UTF-8 US-ASCII ASCII-8BIT ISO-8859-1]).each do |a, b|
  key, value = "a b".encode(a), "c d".encode(b)
  samples << [value, [key]] << [[value], [key]] << [{ key => value }, []]
end
sample_hash = { :f => [nil, { "time" => "+ 0:00", id: 42 }, { b: [], z: {} }], "a" => nil, :b => "end" }
containers = [sample_hash, sample_hash.with_indifferent_access, Class.new(Hash)[sample_hash],
              { none: {}, also_none: [] }, {}, { a: nil }, { z: [[], [], nil] }, { a: { b: {} }, c: true }]
containers.each do |hash|
  [[], [nil], [false], [:name], [+"ns"], ["ns[]"], ["[]suffix"], ["ns\x00[]"], ["x".b], [123]].each do |args|
    samples << [hash, args]
  end
end
512.times do
  tree = sample(rng, values, 4)
  samples << [tree, [[:values, "data", "list[]", "雪"].sample(random: rng)]]
end
expected = samples.map { |obj, args| observe_query(obj, args) }
original = [Object, Array, Hash].map { |klass| klass.instance_method(:to_query) }
2.times { adapter.install!(:to_query) }
abort "to_query not selected" unless adapter.enabled?(:to_query)
abort "unrelated method installed" if adapter.enabled?(:deep_dup)
samples.each_with_index do |(obj, args), i|
  actual = observe_query(obj, args)
  next if actual == expected[i]
  report = ->(row) { [row.first.inspect[0, 160], *row.drop(1)].inspect }
  abort "query mismatch ##{i} on #{[obj, args].inspect[0, 190]}\nexpected #{report.call(expected[i])}\nactual #{report.call(actual)}"
end

def callbacks
  log = []
  from = +"before"
  arg = Object.new
  item = Object.new
  arg.define_singleton_method(:to_param) { log << :key; from }
  item.define_singleton_method(:to_param) { log << :value; from.replace("after"); GC.start; "a b" }
  custom = Object.new
  custom.define_singleton_method(:to_query) { |prefix| log << prefix; "raw!#{prefix}" }
  namespace = +"first"
  key = Object.new
  key.define_singleton_method(:to_s) { namespace.replace("second"); "key" }
  changed = Object.new
  changed.define_singleton_method(:to_query) do |prefix|
    namespace.replace("third")
    GC.start
    "custom:#{prefix}"
  end
  nested = { a: 1, key => changed, b: 2 }.to_query(namespace)
  [item.to_query(arg), { a: [custom], z: nil }.to_query("q"), nested, log]
end
adapted = callbacks
adapter.disable!
abort "conversion order changed" unless adapted == callbacks
abort "originals not restored" unless original == [Object, Array, Hash].map { |klass| klass.instance_method(:to_query) }

# Check dispatch independently of equal output. Changing the escaping
# policy from inside to_param must only affect the second escape.
if %w[jruby truffleruby].include?(RUBY_ENGINE)
  calls = []
  observer = Module.new
  observer.define_method(:query_pair) do |name, value|
    calls << [name, value]
    super(name, value)
  end
  BloodRuby::Inflector.singleton_class.prepend(observer)
  adapter.install!(:to_query)
  abort "wrong escaped pair" unless "a b".to_query("issue[id]") == "issue%5Bid%5D=a+b"
  abort "missed FFI call" unless calls == [["issue[id]", "a b"]]
  custom = Object.new
  custom.define_singleton_method(:to_param) do
    CGI.singleton_class.prepend(Module.new { def escape(str) = "custom(#{str})" })
    "v"
  end
  abort "escaping order changed" unless custom.to_query("a b") == "a+b=custom(v)"
  abort "late escape ignored" unless "v".to_query("k") == "custom(k)=custom(v)"
  abort "custom escape sent to FFI" unless calls.size == 1
  adapter.disable!
else
  CGI.singleton_class.prepend(Module.new { def escape(str) = "custom(#{str})" })
end

# An application's own escaping policy takes priority.
adapter.install!(:to_query)
abort "custom CGI escape ignored" if adapter.enabled?(:to_query) || "v".to_query("k") != "custom(k)=custom(v)"
puts "#{samples.size} query comparisons passed, plus dispatch, GC, selection and custom escaping"
