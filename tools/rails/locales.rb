# frozen_string_literal: true

# One deterministic record per node. Collection lengths delimit nested data.
# Hex keeps newlines, NUL bytes and non-ASCII text unambiguous across engines.
require "yaml"

def write_locale(value)
  if value.is_a?(Hash)
    puts "map #{value.size}"
    value.each { |key, child| write_locale(key); write_locale(child) }
  elsif value.is_a?(Array)
    puts "array #{value.size}"
    value.each { |child| write_locale(child) }
  else
    bytes = value.to_s
    puts "#{value.class} #{bytes.bytesize} #{bytes.unpack1('H*')}"
  end
end

Dir["config/locales/*.yml"].sort.each do |path|
  puts "file #{path}"
  data = YAML.safe_load_file(path, aliases: true, permitted_classes: [Symbol])
  raise "expected a locale mapping in #{path}" unless data.is_a?(Hash) && !data.empty?
  write_locale(data)
end
