# frozen_string_literal: true

# Time the inputs recorded during a separate, untimed boot and request pass.
# The two processes receive the same ordered calls, including duplicates.
require "json"
require "digest"
require "active_support/inflector"
require "active_support/multibyte/unicode"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/erb/util"
require "active_support/core_ext/string/output_safety"
require "active_record"
require "arel"
mode, source, destination = ARGV
require_relative "activate" if mode == "adapter"
abort "unknown mode" unless %w[stock adapter].include?(mode)

def restore(record)
  klass, encoding, frozen, hex, safe = record
  word = [hex].pack("H*").force_encoding(encoding)
  value = case klass
          when "String" then word
          when "Symbol" then word.to_sym
          when "ActiveSupport::SafeBuffer" then ActiveSupport::SafeBuffer.new(word)
          when "Arel::Nodes::SqlLiteral" then Arel::Nodes::SqlLiteral.new(word)
          else raise "unhandled input type #{klass}"
          end
  value.gsub!(/\A/, "") if value.is_a?(ActiveSupport::SafeBuffer) && !safe
  frozen ? value.freeze : value
end

def replay(name, calls)
  case name
  when "underscore"
    calls.each { |word| ActiveSupport::Inflector.underscore(word) }
  when "pluralize"
    calls.each { |word| ActiveSupport::Inflector.pluralize(word) }
  when "singularize"
    calls.each { |word| ActiveSupport::Inflector.singularize(word) }
  when "camelize"
    calls.each { |word, upper| ActiveSupport::Inflector.camelize(word, upper) }
  when "humanize"
    calls.each do |word, capitalize, keep_id|
      ActiveSupport::Inflector.humanize(word, capitalize: capitalize, keep_id_suffix: keep_id)
    end
  when "tidy_bytes"
    calls.each { |word, force| ActiveSupport::Multibyte::Unicode.tidy_bytes(word, force) }
  when "blank?"
    calls.each { |word| word.blank? }
  when "present?"
    calls.each { |word| word.present? }
  when "presence"
    calls.each { |word| word.presence }
  when "html_escape"
    calls.each { |word| ERB::Util.html_escape(word) }
  when "unwrapped_html_escape"
    calls.each { |word| ERB::Util.unwrapped_html_escape(word) }
  when "xml_name_escape"
    calls.each { |word| ERB::Util.xml_name_escape(word) }
  else raise "unknown method #{name}"
  end
end

results = {}
JSON.parse(File.read(source)).each do |name, records|
  raise "empty trace" if records.empty?
  calls = records.map do |record|
    %w[camelize humanize tidy_bytes].include?(name) ? [restore(record.first), *record.drop(1)] : restore(record)
  end
  outputs = calls.map do |input|
    result = case name
             when "humanize"
               ActiveSupport::Inflector.humanize(input[0], capitalize: input[1], keep_id_suffix: input[2])
             when "tidy_bytes" then ActiveSupport::Multibyte::Unicode.tidy_bytes(*input)
             when "blank?" then input.blank?
             when "present?" then input.present?
             when "presence" then input.presence
             when "html_escape" then ERB::Util.html_escape(input)
             when "unwrapped_html_escape" then ERB::Util.unwrapped_html_escape(input)
             when "xml_name_escape" then ERB::Util.xml_name_escape(input)
             else ActiveSupport::Inflector.public_send(name, *input)
             end
    if result.is_a?(String)
      [result.class.name, result.encoding.name, result.frozen?, result.equal?(Array === input ? input.first : input), result.unpack1("H*"), result.html_safe?]
    else
      result
    end
  end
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
    calls: calls.size, unique: records.uniq.size, repeats: repeats,
    inputs_sha256: Digest::SHA256.hexdigest(JSON.generate(records)),
    outputs_sha256: Digest::SHA256.hexdigest(JSON.generate(outputs)),
    ns: ns, allocations: allocations
  }
end
File.write(destination, JSON.pretty_generate(results))
