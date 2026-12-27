# frozen_string_literal: true

if RUBY_ENGINE != "ruby"
  require_relative "inflector_ffi"
else
  require "rbconfig"
  abi = RbConfig::CONFIG.fetch("ruby_version")
  native = File.expand_path("native/#{abi}/inflector_native.so", __dir__)
  require File.file?(native) ? native : "blood_ruby/inflector_native"

  # Use the host Ruby’s interpolation rules for non-UTF-8 query keys.
  module BloodRuby::Inflector::QueryMethods
    def self.join_escaped(key, value)
      "#{key}=#{value}"
    end
  end
end
