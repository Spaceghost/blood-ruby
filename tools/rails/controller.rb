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
require_relative "request_loop"
time_requests(expected)
