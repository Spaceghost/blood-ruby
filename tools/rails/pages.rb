# frozen_string_literal: true

# Run this same program in both standalone interpreters. Uses the real
# Rails test bundle and SQLite. No Blood Ruby component gems or HTTP server.
require "digest"
require "json"

def clock_ns
  Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
end

def cpu_ns
  Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID, :nanosecond)
end

def render(path)
  env = Rack::MockRequest.env_for(path)
  cpu_started = cpu_ns
  started = clock_ns
  status, headers, body = Rails.application.call(env)
  html = +""
  begin
    body.each { |part| html << part }
  ensure
    body.close if body.respond_to?(:close)
  end
  elapsed = clock_ns - started
  cpu = cpu_ns - cpu_started
  mime = headers["content-type"]
  title = html[/<title>(.*?)<\/title>/, 1]
  raise "bad response #{path}: #{status}" unless status == 200 && mime&.start_with?("text/html") && !title.to_s.empty?
  # Match all text, links, attributes, inline scripts and whitespace. Redmine
  # appends a fresh random 8-digit hex suffix to form names on every request.
  tokens = 0
  normalized = html.gsub(/ name="(form|query_form|csv-export-form|issue-form)-[a-f0-9]{8}"/) do
    tokens += 1
    " name=\"#{$1}-00000000\""
  end
  signature = [status, mime, title, normalized.bytesize, tokens, Digest::SHA256.hexdigest(normalized)]
  [elapsed, cpu, signature]
end

raise "test environment required" unless ENV["RAILS_ENV"] == "test"
cpu_started = cpu_ns
started = clock_ns
require File.expand_path("config/environment", Dir.pwd)
boot = clock_ns - started
boot_cpu = cpu_ns - cpu_started
raise "Rails failed to initialize" unless Rails.env.test? && Rails.application.initialized?
raise "expected Redmine fixtures" unless Project.find(1).identifier == "ecookbook" && Issue.exists?(1)

paths = %w[/ /login /projects /issues /issues/1 /projects/ecookbook]
slot = Integer(ENV.fetch("ORDER_SLOT", "0"))
rounds = Integer(ENV.fetch("ROUNDS", "6"))
signatures = {}
first = {}
first_cpu = {}
samples = {}
cpu_samples = {}
paths.each do |path|
  first[path], first_cpu[path], signatures[path] = render(path)
  samples[path] = []
  cpu_samples[path] = []
end
# Exercise both inherited named scopes and chained scopes. A parent-class
# query here can expose private saved queries in an anonymous sidebar.
raise "expected an anonymous session" unless User.current.anonymous?
queries = ProjectQuery.visible.global_or_on_project(nil).sorted.map(&:id)
fields = ProjectCustomField.sorted.visible.pluck(:id)
raise "unexpected anonymous query visibility" unless queries == [11] && fields == [3]

rounds.times do |i|
  paths.length.times do |j|
    path = paths[(slot + i + j) % paths.length]
    elapsed, cpu, signature = render(path)
    raise "response changed for #{path} after warmup" unless signatures.fetch(path) == signature
    samples.fetch(path) << elapsed
    cpu_samples.fetch(path) << cpu
  end
end

data = {
  engine: RUBY_ENGINE, version: RUBY_DESCRIPTION, rails: Rails.version, slot: slot,
  cpu: Integer(ENV.fetch("BR_CPU")),
  redmine: Redmine::VERSION.to_s, sqlite: ActiveRecord::Base.connection.select_value("SELECT sqlite_version()"),
  boot_ns: boot, first_ns: first, ns: samples, rounds: rounds, signatures: signatures,
  boot_cpu_ns: boot_cpu, first_cpu_ns: first_cpu, cpu_ns: cpu_samples,
  queries: queries, fields: fields, peak_rss_kib: File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1].to_i
}
payload = JSON.generate(data)
ARGV.empty? ? puts(payload) : File.write(ARGV.fetch(0), payload)
