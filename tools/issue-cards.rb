#!/usr/bin/env ruby
# frozen_string_literal: true

# Build the examples shown under the issue card chart outside the timed
# processes. The release check compares both arrays against every engine's
# benchmark digests, including stock and accelerated runs.
require "digest"
require "json"

root = ARGV.fetch(0)
report = JSON.parse(File.read(File.expand_path("../results/components.json", __dir__)))
gem "activesupport", report.fetch("ruby").fetch("active_support")
require "active_support/core_ext/string/filters"
require "active_support/core_ext/string/inflections"

# Use the same title, field and model order as benchmark-components.rb.
# Read the fixture as plain text without evaluating YAML or ERB.
fixture = File.read(File.join(root, "test/fixtures/issues.yml"), encoding: "UTF-8")
titles = fixture.scan(/^  subject: (.+)$/).flatten
fields = fixture.scan(/^  ([a-z_]+):/).flatten.uniq
models = Dir.chdir(root) { Dir["app/models/**/*.rb"].sort.map { |f| f.delete_prefix("app/models/").delete_suffix(".rb") } }
inputs = titles.each_with_index.map { |title, i| [title, fields[i % fields.size], models[i % models.size]] }
outputs = inputs.map do |title, field, model|
  [title.parameterize, title.truncate_words(3), field.humanize, model.camelize.titleize]
end
report.each do |engine, run|
  card = run.fetch("summary").fetch("issue_card")
  { "inputs" => inputs, "outputs" => outputs }.each do |key, rows|
    digest = Digest::SHA256.hexdigest(JSON.generate(rows))
    abort "#{engine} issue card #{key} changed" unless digest == card.fetch("#{key}_sha256")
  end
end
puts JSON.generate(inputs: inputs, outputs: outputs)
