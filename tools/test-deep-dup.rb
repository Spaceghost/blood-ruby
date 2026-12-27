# frozen_string_literal: true

require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/hash/indifferent_access"
require "blood_ruby/active_support"

adapter = BloodRuby::ActiveSupport
unless adapter::METHODS.include?(:deep_dup)
  abort "unexpected deep_dup override" if adapter.enabled?(:deep_dup)
  puts "Using the original deep_dup"
  exit
end

class Payload
  attr_reader :calls

  def initialize
    @calls = 0
  end

  def deep_dup
    @calls += 1
    GC.start
    [:custom, @calls]
  end
end

class CopyKey
  attr_reader :tag
  def initialize(tag) = @tag = tag
  def deep_dup = CopyKey.new("dup-#{tag}")
end

def assert_copied(source, copy, path = "root")
  abort "wrong type at #{path}" unless source.class == copy.class
  case source
  when Hash
    abort "same hash at #{path}" if source.equal?(copy) || copy.frozen?
    abort "changed default at #{path}" unless source.default_proc.equal?(copy.default_proc) &&
      source.default.equal?(copy.default) && source.compare_by_identity? == copy.compare_by_identity?
    abort "wrong keys at #{path}" unless source.keys == copy.keys
    source.each_pair { |k, value| assert_copied(value, copy.fetch(k), "#{path}.#{k}") }
  when Array
    abort "changed array at #{path}" unless source.length == copy.length && !source.equal?(copy) && !copy.frozen?
    source.each_index { |i| assert_copied(source[i], copy[i], "#{path}[#{i}]") }
  when String
    abort "wrong copy at #{path}" unless source.b == copy.b && source.encoding == copy.encoding &&
      !source.equal?(copy) && !copy.frozen?
  else
    abort "changed value at #{path}" unless source.eql?(copy)
  end
end

def exercise
  text = +"shared"
  tree = { "field" => [text, text, :token, 0, true, nil, { 雪: "☃" }.freeze].freeze,
           note: "\xff".b, nested: { nil_leaf: nil, fraction: 1.5 }, n: 2**90 }
  dict = Hash.new { |_, k| k }
  dict[:items] = [tree]
  identity = {}.compare_by_identity
  identity[+"abc"] = :first
  identity[+"abc"] = :second
  tree.instance_variable_set(:@ref, text)
  tree.freeze
  [tree, Hash.new(text).merge(tree), dict, identity, tree.with_indifferent_access, Class.new(Hash)[tree]].each do |h|
    assert_copied(h, h.deep_dup)
  end
  out = tree.deep_dup
  abort "lost instance variable" unless out.instance_variable_get(:@ref).equal?(text)
  out["field"].first << "!"
  abort "shared nested strings" unless text == "shared" && out["field"][1] == "shared"
  obj = Payload.new
  h = { CopyKey.new("a") => obj, :id => 7, "obj" => obj, 42 => "anonymous" }.deep_dup
  abort "unexpected copy order" unless h.keys.map { |k| k.is_a?(CopyKey) ? k.tag : k } == [:id, "obj", "dup-a", 42]
  abort "duplicated hooks" unless obj.calls == 2 && h.values == [7, [:custom, 2], [:custom, 1], "anonymous"]
  bad = Object.new
  def bad.deep_dup = raise(ArgumentError, "from hook")
  begin
    { first: "ok", error: bad }.deep_dup
    abort "hook exception lost"
  rescue ArgumentError => error
    raise unless error.message == "from hook"
  end
end

baseline = Hash.instance_method(:deep_dup)
exercise
2.times { adapter.install!(:deep_dup) }
abort "missing deep_dup" unless Hash.instance_method(:deep_dup).owner == adapter::FastHash
exercise
adapter.disable!
abort "deep_dup not restored" unless Hash.instance_method(:deep_dup) == baseline
Hash.prepend(Module.new { def deep_dup = :custom_dup })
adapter.install!(:deep_dup)
abort "overrode application deep_dup" if adapter.enabled?(:deep_dup) || {}.deep_dup != :custom_dup
puts "Hash deep_dup matches defaults, identity, key order, mutable copies, GC, hooks and restoration"
