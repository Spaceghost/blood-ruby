# frozen_string_literal: true

# Preserve the original single-encoding command.
ARGV.replace([ARGV.fetch(0, "bin/blood-ruby"), "GB18030"])
require_relative "test-unicode"
