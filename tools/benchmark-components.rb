# frozen_string_literal: true

# One mode per fresh process. compare-components.py checks every digest
# and balances the order of the stock and adapter measurements.
require "json"
require "digest"
gem "activesupport", ENV["AS_VERSION"] if ENV.key?("AS_VERSION")
require "active_support/version"
require "active_support/inflector"
require "active_support/multibyte/unicode"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/object/to_query"
require "active_support/core_ext/string/filters"
require "active_support/core_ext/string/inflections"
require "active_support/core_ext/string/indent"
require "active_support/core_ext/string/strip"
require "active_support/core_ext/erb/util"
require "active_support/core_ext/string/output_safety"

root, mode, output = ARGV
case mode
when "stock"
  abort "unexpected adapter" if defined?(BloodRuby::ActiveSupport)
when "adapter"
  require "blood-ruby-activesupport"
when "all"
  require "blood_ruby/active_support"
  BloodRuby::ActiveSupport.install!(*BloodRuby::ActiveSupport::METHODS)
else
  abort "specify REDMINE_DIR stock|adapter|all OUTPUT"
end

# Treat Redmine's fixture YAML strictly as text. No ERB or YAML evaluation.
fixture = File.read(File.join(root, "test/fixtures/issues.yml"), encoding: "UTF-8")
subjects = fixture.scan(/^  subject: (.+)$/).flatten
fields = fixture.scan(/^  ([a-z_]+):/).flatten.uniq
values = fixture.scan(/^  [a-z_]+:([^\n]*)$/).flatten.map(&:strip)
records = fixture.split(/^issues_\d+:\s*$/).drop(1).map { |s| s.delete_prefix("\n") }
models = Dir.chdir(root) { Dir["app/models/**/*.rb"].sort.map { |name| name.delete_prefix("app/models/").delete_suffix(".rb") } }
tables = Dir.chdir(root) { Dir["test/fixtures/*.yml"].sort.map { |name| File.basename(name, ".yml") } }
# Fixed source names avoid using either implementation to generate the input.
constants = models.map { |name| name.split("/").map { |part| part.split("_").map(&:capitalize).join }.join("::") }
issues = subjects.each_with_index.map { |title, i| [title, fields[i % fields.size], models[i % models.size]] }
# Build both forms independently of the methods under test.
symbol_issues = issues.map do |title, field, model|
  { id: 17, subject: title, tracker: { type: model, active: true },
    fields: [{ name: field, values: [title, nil] }, { name: "priority", value: 3 }], labels: { 雪: "ruby" } }
end
string_issues = issues.map do |title, field, model|
  { "id" => 17, "subject" => title, "tracker" => { "type" => model, "active" => true },
    "fields" => [{ "name" => field, "values" => [title, nil] }, { "name" => "priority", "value" => 3 }],
    "labels" => { "雪" => "ruby" } }
end
flat_strings = subjects.each_with_index.map do |title, i|
  fields.each_with_index.to_h { |field, j| [field, j.zero? ? title : values[(i + j) % values.size]] }
end
flat_symbols = flat_strings.map { |row| row.to_h { |name, value| [name.to_sym, value] } }
# Prefix real issue subjects with multilingual labels and group six
# consecutive issues for the long cases. All source construction and
# canonical decomposition happen before any warmup or measurement.
labels = ["München · Straße", "Zürich / Œuvre", "Kraków – Łódź", "Café déjà vu",
          "İzmir · 東京", "São Paulo – ação", "Montréal · vélo"]
multilingual = subjects.each_with_index.map { |s, i| "#{labels[i % labels.length]} · #{s}" }
decomposed = multilingual.map { |s| s.unicode_normalize(:nfd) }
digests = multilingual.each_index.map do |i|
  6.times.map { |j| decomposed[(i + j) % decomposed.size] }.join(" / ")
end
raise "missing long UTF-8 inputs" unless digests.all? { |t| t.bytesize >= 192 }
# Read just the two quoted messages from Redmine without loading its backend.
english = File.read(File.join(root, "config/locales/en.yml"), encoding: "UTF-8")
def notice(text, key)
  text[/^  #{Regexp.escape(key)}: "([^"\n]+)"$/, 1] or raise "missing message #{key}"
end
updates = %w[text_issue_added text_issue_updated].map { |key| notice(english, key) }
errors = %w[notice_failed_to_save_issues notice_failed_to_save_time_entries].map { |key| notice(english, key) }
messages = subjects.each_index.map do |i|
  [updates[i % updates.size], { id: i + 101, author: %w[José Martin 早川][i % 3] }]
end
failures = subjects.each_index.map do |i|
  [errors[i % errors.size], { count: 2, total: 12, ids: "#{i + 1}, #{i + 2}" }]
end
bulletins = messages.each_with_index.map do |(msg, values), i|
  failure, ids = failures[i]
  [[msg, failure, "%{author} · %{id} · 100%%"].join("\n") * 4, values.merge(ids)]
end
interpolate = ->(row) { I18n.interpolate(row[0], row[1]) }
jobs = {
  "stringify_keys" => [flat_symbols, ->(h) { h.stringify_keys }],
  "symbolize_keys" => [flat_strings, ->(h) { h.symbolize_keys }],
  "deep_dup" => [symbol_issues, ->(h) { h.deep_dup }],
  "to_query" => [symbol_issues, ->(h) { h.to_query }],
  "to_query_flat" => [flat_symbols, ->(h) { h.to_query }],
  "to_query_namespace" => [string_issues, ->(h) { h.to_query("issues[]") }],
  "deep_stringify_keys" => [symbol_issues, ->(h) { h.deep_stringify_keys }],
  "deep_symbolize_keys" => [string_issues, ->(h) { h.deep_symbolize_keys }],
  "pluralize" => [models, ->(s) { s.pluralize }],
  "singularize" => [tables, ->(s) { s.singularize }],
  "tableize" => [constants, ->(s) { s.tableize }],
  "classify" => [tables, ->(s) { s.classify }],
  "dasherize" => [models, ->(s) { s.dasherize }],
  "underscore" => [constants, ->(s) { s.underscore }],
  "camelize" => [models, ->(s) { s.camelize }],
  "humanize" => [fields, ->(s) { s.humanize }],
  "titleize" => [constants, ->(s) { s.titleize }],
  "parameterize" => [subjects, ->(s) { s.parameterize }],
  "interpolate" => [messages, interpolate],
  "interpolate_notice" => [failures, interpolate],
  "interpolate_long" => [bulletins, interpolate],
  "transliterate_ascii" => [subjects, ->(s) { ActiveSupport::Inflector.transliterate(s) }],
  "transliterate" => [multilingual, ->(s) { ActiveSupport::Inflector.transliterate(s) }],
  "transliterate_decomposed" => [decomposed, ->(s) { ActiveSupport::Inflector.transliterate(s) }],
  "transliterate_long" => [digests, ->(s) { ActiveSupport::Inflector.transliterate(s) }],
  "parameterize_unicode" => [multilingual, ->(s) { s.parameterize }],
  "parameterize_long" => [digests, ->(s) { s.parameterize }],
  "truncate" => [subjects, ->(s) { s.truncate(20) }],
  "truncate_separator" => [subjects, ->(s) { s.truncate(20, separator: " ", omission: "…") }],
  "truncate_unicode" => [records.map { |s| "変更 · #{s}" }, ->(s) { s.truncate(80, separator: " ", omission: "…") }],
  "remove" => [subjects, ->(s) { s.remove(" ") }],
  "remove!" => [subjects, ->(s) { s.dup.remove!(" ") }],
  "unwrapped_html_escape" => [subjects, ->(s) { ERB::Util.unwrapped_html_escape(s) }],
  "html_escape" => [subjects, ->(s) { ERB::Util.html_escape(s) }],
  "html_escape_once" => [records, ->(s) { ERB::Util.html_escape_once(s) }],
  "truncate_words" => [subjects, ->(s) { s.truncate_words(3) }],
  "truncate_words_omission" => [subjects, ->(s) { s.truncate_words(3, omission: "…") }],
  "truncate_words_separator" => [models, ->(s) { s.truncate_words(2, separator: "/", omission: "/…") }],
  "truncate_words_long" => [records, ->(s) { s.truncate_words(50, omission: "…") }],
  "truncate_bytes_no_omission" => [records, ->(s) { s.truncate_bytes(96, omission: nil) }],
  "truncate_bytes_marker" => [subjects.map { |s| "更新 👩🏽‍💻 · #{s}" }, ->(s) { s.truncate_bytes(18, omission: "..") }],
  "truncate_bytes" => [records, ->(s) { s.truncate_bytes(96) }],
  "truncate_bytes_unicode" => [subjects.map { |s| "更新 👩🏽‍💻 · #{s}" }, ->(s) { s.truncate_bytes(18) }],
  "json_escape" => [records.map { |s| JSON.generate({ issue: s }) }, ->(s) { ERB::Util.json_escape(s) }],
  "tidy_bytes" => [subjects, ->(s) { ActiveSupport::Multibyte::Unicode.tidy_bytes(s) }],
  "tidy_bytes_unicode" => [subjects.map { |s| "更新 · #{s}" }, ->(s) { ActiveSupport::Multibyte::Unicode.tidy_bytes(s) }],
  "tidy_bytes_repair" => [subjects.map { |s| "\x93#{s}\x94" }, ->(s) { ActiveSupport::Multibyte::Unicode.tidy_bytes(s) }],
  "tidy_bytes_force" => [subjects.map { |s| "\x93#{s}\x94" }, ->(s) { ActiveSupport::Multibyte::Unicode.tidy_bytes(s, true) }],
  "blank?" => [values, ->(s) { s.blank? }],
  "present?" => [values, ->(s) { s.present? }],
  "presence" => [values, ->(s) { s.presence }],
  "xml_name_escape" => [fields, ->(s) { ERB::Util.xml_name_escape(s) }],
  "xml_name_escape_unicode" => [issues.map { |title, field, _| "#{field} × #{title}" }, ->(s) { ERB::Util.xml_name_escape(s) }],
  "squish" => [records, ->(s) { s.squish }],
  "squish!" => [records, ->(s) { s.dup.squish! }],
  "indent" => [records, ->(s) { s.indent(2) }],
  "indent!" => [records, ->(s) { s.dup.indent!(2) }],
  "strip_heredoc" => [records, ->(s) { s.strip_heredoc }],
  "issue_card" => [issues, ->(row) {
    title, field, model = row
    [title.parameterize, title.truncate_words(3), field.humanize, model.camelize.titleize]
  }]
}

def batch(inputs, op, repeats)
  repeats.times { inputs.each(&op) }
end

# JSON objects lose symbol keys. Capture the key classes and insertion order
# before serialization so an unconverted subtree cannot pass the checksum.
def tagged(item)
  case item
  when Hash then ["hash", item.map { |k, v| [k.class.name, k.to_s, tagged(v)] }]
  when Array then item.map { |v| tagged(v) }
  else item
  end
end

def digest(items)
  items = tagged(items) if items.first.is_a?(Hash)
  # JSON cannot contain malformed UTF-8. Keep each encoding and byte,
  # including the deliberate Windows-1252 quotes in the repair workloads.
  if items.any? { |item| item.is_a?(String) && !item.valid_encoding? }
    items = items.map { |s| [s.encoding.name, s.unpack1("H*")] }
  end
  Digest::SHA256.hexdigest(JSON.generate(items))
end

def counter
  GC.stat(:total_allocated_objects) if RUBY_ENGINE == "ruby"
end

warm = Integer(ENV.fetch("WARMUP", "10000"))
calls = Integer(ENV.fetch("CALLS", "15000"))
rounds = Integer(ENV.fetch("ROUNDS", "7"))
rows = {}
jobs.to_a.shuffle(random: Random.new(Integer(ENV.fetch("ORDER_SEED", "7157")))).each do |key, (inputs, op)|
  abort "empty #{key} workload" if inputs.empty?
  before = digest(inputs)
  expected = digest(inputs.map(&op))
  abort "wrong flat strings" if key == "stringify_keys" && digest(flat_strings) != expected
  abort "wrong flat symbols" if key == "symbolize_keys" && digest(flat_symbols) != expected
  abort "wrong duplicate" if key == "deep_dup" && before != expected
  if key == "deep_stringify_keys" || key == "deep_symbolize_keys"
    reference = key == "deep_stringify_keys" ? string_issues : symbol_issues
    abort "wrong keys from #{key}" unless digest(reference) == expected
  end
  repeats = calls.fdiv(inputs.size).ceil
  batch(inputs, op, warm.fdiv(inputs.size).ceil)
  ns, allocations = [], []
  rounds.times do
    objects = counter
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    batch(inputs, op, repeats)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
    allocations << counter - objects if objects
    ns << elapsed
  end
  abort "unstable output from #{key}" unless digest(inputs.map(&op)) == expected && digest(inputs) == before
  rows[key] = { inputs: inputs.size, inputs_sha256: before, outputs_sha256: expected,
                operations: inputs.size * repeats, ns: ns, allocations: allocations }
end
packages = %w[blood-ruby-inflector blood-ruby-activesupport].filter_map { |name| Gem.loaded_specs[name] }
paths = JSON.parse(ENV.fetch("COMPONENT_FILES", "{}"))
installed = packages.to_h do |spec|
  files = paths.fetch(spec.file_name, []).to_h do |name|
    [name, Digest::SHA256.file(File.join(spec.full_gem_path, name)).hexdigest]
  end
  [spec.file_name, files]
end
data = {
  ruby: RUBY_DESCRIPTION, engine: RUBY_ENGINE, active_support: ActiveSupport::VERSION::STRING,
  mode: mode, warmup: warm, calls: calls, rounds: rounds,
  enabled: mode == "stock" ? [] : BloodRuby::ActiveSupport::METHODS.select { |m| BloodRuby::ActiveSupport.enabled?(m) },
  gems: packages.map(&:file_name), installed: installed,
  jobs: rows
}
File.write(output, JSON.pretty_generate(data) + "\n")
