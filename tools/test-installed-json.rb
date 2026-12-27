# frozen_string_literal: true

# Run with the upstream json 3.3.2, bigdecimal 4.1.4 and activesupport 8.1.4.1 gems.
require "rubygems"
require "json"
require "stringio"
require "bigdecimal"

raise unless JSON::VERSION == "3.3.2" && Gem.loaded_specs["json"].version.to_s == JSON::VERSION
raise if require("json") || require("json/ext/parser") || require("json/ext/generator")
raise unless JSON::Parser == JSON::Ext::Parser && JSON::State == JSON::Ext::Generator::State
raise unless JSON.load(StringIO.new("[1, true, null]")) == [1, true, nil]
raise unless JSON.generate("💎", ascii_only: true).downcase == '"\ud83d\udc8e"'
raise unless JSON.parse('"\ud83d\udc8e"') == "💎"

coder = JSON::Coder.new(symbolize_names: true)
record = { title: "café", price: 5, status: [true, nil] }
raise unless coder.load(coder.dump(record)) == record
raise unless JSON.parse('{"note":1,"note":2}', allow_duplicate_key: true) == { "note" => 2 }
begin
  JSON.parse('{"note":1,"\u006eote":2}')
  raise "duplicate key accepted"
rescue JSON::ParserError
end

raise unless JSON.parse("42", on_load: :to_s) == "42"
raise unless JSON.parse("1.5", decimal_class: nil) == 1.5
begin
  JSON.parse("0", on_load: Object.new)
  raise "invalid callback accepted"
rescue TypeError
end

prices = JSON.parse("[3.14159265358979323846,5,1.23e-3]", decimal_class: BigDecimal)
raise unless prices.map(&:class) == [BigDecimal, Integer, BigDecimal]
raise unless prices.first.to_s("F") == "3.14159265358979323846" && prices.last.to_s("F") == "0.00123"
events = []
callback = lambda do |item|
  GC.start
  events << [item.class, item.frozen?]
  Integer === item ? item + 1 : item
end
result = JSON.parse('{"x":[1.5,2]}', decimal_class: String, on_load: callback, freeze: true)
raise unless result == { "x" => ["1.5", 3] }
raise unless events == [[String, true], [String, false], [Integer, true], [Array, true], [Hash, true]]

require "active_support"
require "active_support/json"

class SampleIssue
  def as_json(options = nil)
    { text: "Crème <span>", count: 2 }
  end
end

raise unless ActiveSupport::VERSION::STRING == "8.1.4.1"
encoded = ActiveSupport::JSON.encode(SampleIssue.new)
raise unless encoded == '{"text":"Crème \u003cspan\u003e","count":2}'
raise unless ActiveSupport::JSON.decode(encoded, symbolize_names: true) == SampleIssue.new.as_json
