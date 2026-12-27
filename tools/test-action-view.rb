# frozen_string_literal: true

# Run standalone against Action View 7.2, 8.0 or 8.1, or inside Redmine.
gem "actionview", ENV.fetch("ACTIONVIEW") if ENV["ACTIONVIEW"] && !defined?(Bundler)
require "blood_ruby/active_support"
Adapter = BloodRuby::ActiveSupport
abort "these tests require the CRuby bridge" unless Adapter::METHODS.include?(:tag_options)
Adapter.install! if ENV["HOOK_FIRST"]
require "action_view"
require "active_support/all"
ActionView::Base # trigger Rails' :action_view load hook
Helper = ActionView::Helpers::TagHelper
Builder = Helper::TagBuilder
class CustomBuilder < Builder
  def tag_option(*) = "custom"
end
builder = Builder.new(nil)
if ENV["HOOK_FIRST"]
  raise "load hook did not run" unless builder.method(:tag_options).owner == Adapter::FastTags
end
Adapter.disable!

def snapshot(builder, options, escape)
  value = builder.tag_options(options, escape)
  value && [value.class, value.encoding.name, value.b, value.frozen?, value.html_safe?]
rescue StandardError => error
  [error.class, error.message]
end

# Include every byte in the key and value positions. A fallback must
# discard the entire partial string, with no extra calls to user objects.
def cases
  rows = [nil, {}, { id: 12, class: :selected, checked: true, hidden: false },
    { "aria-label" => "雪", "size" => 0, "defer" => nil },
    { data: { title: "<em>", foo: "á" }, aria: { hidden: false } },
    { class: ["row", { selected: true }] }, { id: 42, title: "<b>x</b>".html_safe },
    { id: 12, disabled: "no", selected: 0, checked: false }, { title: false, flag: true },
    { style: :"" }, { id: 10**100 }, { hidden: false, id: nil }, { " " => "x" },
    { name: /foo/ }, { title: "x" * 2_048 }, { title: "%{tag}", "ü" => :yes },
    { a: "ok", b: "\n\"quoted\" '<x>' & " }, { a: "ok", b: :'"x"' }]
  options = { id: "issue", href: "/" }
  def options.each_pair
    yield :override, 4
  end
  rows << options
  value = +"safe"
  def value.to_s = "<changed>"
  rows << { title: value }
  256.times do |byte|
    char = byte.chr(Encoding::BINARY)
    [Encoding::UTF_8, Encoding::BINARY, Encoding::US_ASCII].each do |encoding|
      text = ("a".b + char + "z".b).force_encoding(encoding)
      rows << { id: 34, text => "first", checked: true }
      rows << { id: 34, href: text, lang: "en" }
    end
  end
  rng = Random.new(1978)
  1_000.times do
    keys = [:data, "id", :selected, :class, :hidden, "data-label", :aria, "on click", :x, :lang]
    values = [true, false, nil, 123, "", :blue, "a & b", "'quote'", "first", "d'été", "'".html_safe]
    rows << keys.sample(rng.rand(1..keys.size), random: rng).to_h { |k| [k, values.sample(random: rng)] }
  end
  rows
end

inputs = cases.product([true, false])
expected = inputs.map { |opts, escape| snapshot(builder, opts, escape) }
[[:tag_options], Adapter::DEFAULTS, []].each do |selected|
  selected.empty? ? Adapter.disable! : Adapter.install!(*selected)
  raise "unexpected owner" unless (builder.method(:tag_options).owner == Adapter::FastTags) == !selected.empty?
  raise "bypassed subclass" unless CustomBuilder.new(nil).tag_options({ id: 42 }) == " custom"
  inputs.each_with_index do |(opts, escape), i|
    actual = snapshot(builder, opts, escape)
    raise "tag options mismatch #{i}: #{actual.inspect} vs #{expected[i].inspect}" unless actual == expected[i]
  end
end

probe = ->(values) { BloodRuby::Inflector.tag_attributes(builder, Builder, values, Helper::TAG_TYPES) }
raise "missed fast path" unless probe.call({ "id" => 42, selected: true, hidden: nil, class: :row }) ==
  ' id="42" selected="selected" class="row"'
raise "empty attributes" unless probe.call({ checked: false, hidden: nil }) == false
["<", ">", "&", '"', "'", "á", "x".html_safe, "x" * 2048].each do |value|
  raise "must defer to Rails" unless probe.call({ id: 1, title: value }).nil?
end
Builder.prepend(Module.new { def tag_option(*) = "overridden" })
Adapter.install!(:tag_options)
raise "modified builder" if Adapter.enabled?(:tag_options) || builder.tag_options({ id: 42 }) != " overridden"
puts "#{inputs.size} Action View attribute cases matched in three installation states"
