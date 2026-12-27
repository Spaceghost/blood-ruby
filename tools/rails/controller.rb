# frozen_string_literal: true

# Exercise actual Rails dispatch without loading a template engine or a DB.
# Each request gets a fresh Rack environment and controller.
require "active_support/all"
require "action_controller"
require "rack/mock"

class IssuesEndpoint < ActionController::Metal
  def show
    self.content_type = "application/json"
    self.response_body = ActiveSupport::JSON.encode(id: params[:id].to_i, status: params[:filters]["status"])
  end
end

ENDPOINT = IssuesEndpoint.action(:show)

def serve
  env = Rack::MockRequest.env_for("/issues/show?id=42&filters[status]=open")
  status, headers, body = ENDPOINT.call(env)
  json = +""
  begin
    body.each { |part| json << part }
  ensure
    body.close if body.respond_to?(:close)
  end
  [status, headers["content-type"], json]
end

expected = serve
raise "wrong response" unless expected.first == 200 && expected[1].start_with?("application/json") &&
  expected.last == '{"id":42,"status":"open"}'
p expected
rounds, count = ARGV.map(&:to_i)
if rounds && rounds > 0
  16.times { raise "warmup changed response" unless serve == expected }
  samples = []
  cpu = File.read("/proc/self/schedstat").to_i if ARGV[2] == "cpu"
  rounds.times do
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    count.times { raise "response changed" unless serve == expected }
    samples << (Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start)
  end
  cpu = File.read("/proc/self/schedstat").to_i - cpu if cpu
  samples.each { |ns| puts ns }
  puts "cpu #{cpu}" if cpu
end
