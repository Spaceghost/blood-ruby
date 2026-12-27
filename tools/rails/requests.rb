# frozen_string_literal: true

# Boot the unmodified Redmine tree. Replay a real public project, issue,
# list, dashboard and login through Rack in-process. No listening socket.
require "json"
require "digest"

mode = ARGV.fetch(0)
def now
  Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
end
def allocated
  GC.stat(:total_allocated_objects)
end

start = now
case mode
when "trace"
  require "active_support/inflector"
  require "active_support/multibyte/unicode"
  require "active_support/core_ext/object/blank"
  require "active_support/core_ext/erb/util"
  require "active_support/core_ext/string/output_safety"

  module Calls
    LOG = %w[underscore camelize humanize pluralize singularize blank? present? presence tidy_bytes xml_name_escape html_escape unwrapped_html_escape].to_h { |name| [name, []] }

    # Preserve bytes, encoding, subclass and mutability. Keep the raw trace
    # local to this isolated run. Only digests and counts enter the report.
    def self.capture(value)
      word = value.to_s
      [value.class.name, word.encoding.name, value.frozen?, word.unpack1("H*"),
       value.is_a?(ActiveSupport::SafeBuffer) && value.html_safe?]
    end

    def underscore(value)
      LOG["underscore"] << Calls.capture(value) if value.instance_of?(String)
      super
    end

    def pluralize(value, locale = :en)
      LOG["pluralize"] << Calls.capture(value) if locale == :en && value.instance_of?(String)
      super
    end

    def singularize(value, locale = :en)
      LOG["singularize"] << Calls.capture(value) if locale == :en && value.instance_of?(String)
      super
    end

    def camelize(value, upper = true)
      if value.instance_of?(String)
        LOG["camelize"] << [Calls.capture(value), !!upper && upper != :lower]
      end
      super
    end

    def humanize(value, capitalize: true, keep_id_suffix: false)
      if value.instance_of?(String)
        LOG["humanize"] << [Calls.capture(value), !!capitalize, !!keep_id_suffix]
      end
      super
    end

    module Strings
      def present?
        LOG["present?"] << Calls.capture(self)
        super
      end

      def presence
        LOG["presence"] << Calls.capture(self)
        super
      end

      def blank?
        LOG["blank?"] << Calls.capture(self)
        super
      end
    end

    module Unicode
      def tidy_bytes(value, force = false)
        LOG["tidy_bytes"] << [Calls.capture(value), !!force] if value.is_a?(String)
        super
      end
    end

    module Names
      def html_escape(value)
        LOG["html_escape"] << Calls.capture(value) if value.is_a?(String)
        super
      end

      def unwrapped_html_escape(value)
        LOG["unwrapped_html_escape"] << Calls.capture(value) if value.is_a?(String)
        super
      end

      def xml_name_escape(value)
        LOG["xml_name_escape"] << Calls.capture(value)
        super
      end
    end
  end
  ActiveSupport::Inflector.singleton_class.prepend(Calls)
  String.prepend(Calls::Strings)
  ActiveSupport::Multibyte::Unicode.singleton_class.prepend(Calls::Unicode)
  ERB::Util.singleton_class.prepend(Calls::Names)
when "adapter"
  require_relative "activate"
when "text", "yaml"
  require "blood_ruby/active_support"
  adapter = BloodRuby::ActiveSupport
  adapter.install!(*(mode == "text" ? adapter::DEFAULTS - [:yaml] : [:yaml]))
when "stock", "attributes"
  # No additional requires or monkey patches.
else
  abort "unknown mode"
end
require File.expand_path("config/environment", Dir.pwd)
boot = now - start
raise "test environment required" unless Rails.env.test?
raise "expected project fixtures" unless Project.find(1).identifier == "ecookbook" && Issue.exists?(1)

paths = %w[/ /login /projects /issues /issues/1 /projects/ecookbook]
def fetch_page(path)
  env = Rack::MockRequest.env_for(path)
  before = allocated
  start = now
  status, headers, body = Rails.application.call(env)
  html = +""
  begin
    body.each { |part| html << part }
  ensure
    body.close if body.respond_to?(:close)
  end
  ns = now - start
  count = allocated - before
  raise "#{path} failed: #{status}" unless status == 200 && headers["content-type"].start_with?("text/html")
  title = html[/<title>(.*?)<\/title>/, 1]
  raise "no page title for #{path}" if title.to_s.empty?
  # Ignore request-specific cookies, timestamps, CSRF tokens and nonces.
  # Match the rendered structure, title and status before timing comparisons.
  tags = html.scan(/<\/?[a-z0-9-]+/i)
  raise "incomplete page for #{path}" if tags.size < 50
  [ns, count, [status, title, Digest::SHA256.hexdigest(tags.join(" "))]]
end

if mode == "attributes"
  require_relative "tag_replay"
  data = TagReplay.run { paths.each { |path| fetch_page(path) } }
  File.write(ARGV.fetch(1), JSON.pretty_generate(data))
  puts "Action View rendered #{data[:calls]} matching attribute sets (#{data[:hits]} native)"
  exit
end
signatures = paths.to_h { |path| [path, fetch_page(path).last] }
if mode == "trace"
  File.write(ARGV.fetch(1), JSON.generate(Calls::LOG))
  puts Calls::LOG.transform_values(&:size).inspect
  exit
end
samples = paths.to_h { |path| [path, { ns: [], allocations: [] }] }
rng = Random.new(Integer(ENV.fetch("ORDER_SEED", 27182)))
Integer(ENV.fetch("ROUNDS", 7)).times do
  paths.shuffle(random: rng).each do |path|
    ns, count, signature = fetch_page(path)
    raise "structure changed for #{path}" unless signatures.fetch(path) == signature
    samples[path][:ns] << ns
    samples[path][:allocations] << count
  end
end
# Inspect one more round outside every timer. The digest compares the actual
# YAML emitted by Active Record without storing data from the fixtures.
module StreamTrace
  OUTPUT = []
  LOOKUPS = []

  def yaml(io = nil, options = {})
    result = super
    raise "unexpected YAML sink" if io || !result.instance_of?(String)
    OUTPUT << [result.encoding.name, result.frozen?, Digest::SHA256.hexdigest(result)]
    result
  end

  private
    def require(path)
      LOOKUPS << path if path == "stringio"
      super
    end
end
enabled = if defined?(BloodRuby::ActiveSupport)
  BloodRuby::ActiveSupport::METHODS.select { |name| BloodRuby::ActiveSupport.enabled?(name) }
else
  []
end
Psych::Nodes::Stream.prepend(StreamTrace)
paths.each { |path| raise "extra request changed" unless signatures[path] == fetch_page(path).last }
data = {
  slot: Integer(ENV.fetch("ORDER_SLOT", 0)), seed: Integer(ENV.fetch("ORDER_SEED", 27182)),
  enabled: enabled, psych: Psych::VERSION,
  yaml: { dumps: StreamTrace::OUTPUT.size, stringio_requires: StreamTrace::LOOKUPS.size,
          sha256: Digest::SHA256.hexdigest(JSON.generate(StreamTrace::OUTPUT)) },
  mode: mode, ruby: RUBY_DESCRIPTION, rails: Rails.version,
  redmine: Redmine::VERSION.to_s, sqlite: ActiveRecord::Base.connection.select_value("SELECT sqlite_version()"),
  fixtures: { projects: Project.count, issues: Issue.count, users: User.count },
  boot_ns: boot, signatures: signatures, samples: samples
}
File.write(ARGV.fetch(1), JSON.pretty_generate(data))
puts "#{mode}: #{paths.size} routes rendered, #{samples.values.first[:ns].size} samples per route"
