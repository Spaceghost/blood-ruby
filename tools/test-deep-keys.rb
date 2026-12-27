# frozen_string_literal: true

# Compare the shape, key metadata, identity of leaves, and exceptions, not
# just Hash#== (which would overlook insertion order and key encodings).
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/hash/indifferent_access"
require "blood_ruby/active_support"

def describe_keys(node)
  case node
  when Hash
    pairs = node.map do |key, child|
      desc = case key
             when String then [key.class, key.b, key.encoding, key.frozen?]
             when Symbol then [key.class, key.name.b, key.encoding]
             else [key.class, key]
             end
      [desc, describe_keys(child)]
    end
    [node.class, node.frozen?, node.compare_by_identity?, node.default_proc, node.default, pairs]
  when Array
    [node.class, node.frozen?, node.map { |child| describe_keys(child) }]
  else
    [node.class, node.object_id]
  end
end

def converted(input, method)
  describe_keys(input.public_send(method))
rescue StandardError => error
  [error.class, error.message]
end

def sample_tree(rng, keys, depth)
  return [nil, true, false, 27, :id, +"issue", Object.new].sample(random: rng) if depth.zero?
  if rng.rand(4).zero?
    return Array.new(rng.rand(0..4)) { sample_tree(rng, keys, depth - 1) }
  end
  result = {}
  rng.rand(0..6).times do
    result[keys.sample(random: rng)] = sample_tree(rng, keys, depth - 1)
  end
  rng.rand(3).zero? ? result.freeze : result
end

adapter = BloodRuby::ActiveSupport
methods = [:deep_stringify_keys, :deep_symbolize_keys]
shallow = %i[stringify_keys symbolize_keys] & adapter::METHODS
owners = methods.map { |name| Hash.instance_method(name) }
rng = Random.new(9427)
keys = [:id, "id", :name, "name", "赤", :"赤", "user_id", :user_id,
        "nul\0key", "two words", "".b, "x".encode("US-ASCII")]
custom = Class.new do
  def to_s = "sample"
  def to_sym = raise(ArgumentError, "keep object")
end.new
unusual = [nil, true, 34, 3.1, custom, "bad\x81", "\xE0".b, "é".encode("UTF-16LE")]
leaf = +"keep"
base = { id: 1, "id" => 2, "items" => [{ :"雪" => leaf }, nil, { id: 3 }, false] }.freeze
identity = {}.compare_by_identity
identity["x".dup] = 1
identity["x".dup] = 2
derived = Class.new(Hash)
nested = Class.new(Array)
inputs = [base, {}, { empty: [[], {}, nil] }, identity, derived[base], { nested: derived[base] },
          { rows: nested[base] }, Hash.new(5).merge(base), Hash.new { |_, key| key }.merge(base),
          base.with_indifferent_access, { labels: base.with_indifferent_access }]
unusual.each { |key| inputs << { key => leaf, :nested => [{ key => leaf }] } }
inputs << { "id" => 1 }.tap { |hash| def hash.deep_transform_keys = { override: true } }
inputs << { safe: 55.times.reduce({}) { |hash, _| { x: hash } } }
512.times { inputs << { rows: sample_tree(rng, keys, 4) } }
expected = methods.map { |m| inputs.map { |input| converted(input, m) } }
unchanged = inputs.map { |input| describe_keys(input) }
shallow_expected = shallow.map { |m| inputs.map { |input| converted(input, m) } }
2.times { adapter.install!(*methods, *shallow) }
comparisons = 0
shallow.each_with_index do |name, index|
  abort "missing #{name}" unless Hash.instance_method(name).owner == adapter::FastHash
  inputs.each_with_index do |input, i|
    abort "mismatch in #{name} on tree #{i}" unless converted(input, name) == shallow_expected[index][i]
    abort "mutated tree #{i}" unless describe_keys(input) == unchanged[i]
    comparisons += 1
  end
  abort "copied a shallow value" unless base.public_send(name).values.last.equal?(base["items"])
end
methods.each_with_index do |name, index|
  abort "missing #{name}" unless Hash.instance_method(name).owner == adapter::FastKeys
  inputs.each_with_index do |input, i|
    abort "mismatch in #{name} on tree #{i}" unless converted(input, name) == expected[index][i]
    abort "mutated tree #{i}" unless describe_keys(input) == unchanged[i]
    comparisons += 1
  end
end
copy = base.deep_stringify_keys
abort "wrong leaves" unless copy["items"][0]["雪"].equal?(leaf)
abort "reused input" if copy.equal?(base) || copy["items"].equal?(base["items"]) ||
                        copy["items"][0].equal?(base["items"][0])
copy["items"][0].clear
abort "input changed" if base["items"][0].empty?
adapter.install!(:deep_symbolize_keys)
abort "shallow selection leaked" if shallow.any? { |m| Hash.instance_method(m).owner == adapter::FastHash }
abort "selection leaked" unless Hash.instance_method(:deep_stringify_keys) == owners.first
adapter.disable!
abort "originals not restored" unless owners == methods.map { |name| Hash.instance_method(name) }
if RUBY_ENGINE != "blood-ruby"
  # CRuby 3.2 and 3.3 use an internal Ruby definition for Symbol#to_sym.
  # An application override made after activation still needs to win.
  adapter.install!(*methods)
  Symbol.prepend(Module.new do
    def to_sym
      equal?(:before) ? :after : super
    end

    def name
      equal?(:before) ? "renamed" : super
    end
  end)
  adapter.install!(*methods, *shallow)
  data = { before: "value" }
  unless shallow.empty?
    abort "ignored shallow Symbol#to_sym" unless data.symbolize_keys == { after: "value" }
    abort "ignored shallow Symbol#name" unless data.stringify_keys == { "renamed" => "value" }
  end
  abort "ignored Symbol#to_sym" unless data.deep_symbolize_keys == { after: "value" }
  abort "ignored Symbol#name" unless data.deep_stringify_keys == { "renamed" => "value" }
  adapter.disable!
end
# Existing application overrides of Rails' traversal must remain effective.
Hash.prepend(Module.new { def deep_transform_keys = { override: true } })
adapter.install!(*methods)
abort "changed custom conversion" if methods.any? { |name| adapter.enabled?(name) || base.public_send(name) != { override: true } }
puts "#{comparisons} key comparisons passed, plus identity, selection and override checks"
