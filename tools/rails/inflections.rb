# The host creates this list once. Run stock Rails on both interpreters
# and repeat in the Blood VM with the locally installed gems enabled.
require "active_support/inflector"
if ARGV[1] == "adapter"
  adapter = BloodRuby::ActiveSupport
  abort "missing naming methods" unless ActiveSupport::Inflector.method(:pluralize).owner == adapter::FastMethods
  abort "missing string methods" unless "x".method(:squish).owner == adapter::FastStrings
  abort "unexpected rules" unless adapter::English.apply("child", true) == "children"
else
  abort "unexpected adapter" if defined?(BloodRuby::ActiveSupport)
end
operations = [:pluralize, :singularize, :camelize, :underscore, :tableize, :classify,
              :humanize, :titleize, :parameterize, :demodulize, :deconstantize, :foreign_key, :dasherize]
File.read(ARGV[0]).split("\n").each do |item|
  operations.each do |operation|
    p [item, operation, ActiveSupport::Inflector.send(operation, item)]
  end
end
