# frozen_string_literal: true

# This standalone Rails endpoint reads the Redmine issue fixtures. It uses
# local Active Record models and leaves the application itself unloaded.
require "active_support/all"
require "active_record"
require "action_controller"
require "rack/mock"

ActiveRecord::Base.establish_connection(
  adapter: "sqlite3",
  database: File.expand_path("db/blood_ruby.sqlite3"),
  readonly: true
)

class Project < ActiveRecord::Base
  has_many :issues
end

class IssueStatus < ActiveRecord::Base
end

class Issue < ActiveRecord::Base
  belongs_to :project
  belongs_to :status, class_name: "IssueStatus"
end

class OpenIssues < ActionController::Metal
  def index
    rows = Issue.joins(:status, :project)
      .where(projects: { identifier: params[:project] }, issue_statuses: { is_closed: false })
      .order(:id).limit(10).pluck(:id, :subject, "issue_statuses.name")
    self.content_type = "application/json"
    self.response_body = ActiveSupport::JSON.encode(rows)
  end
end

ENDPOINT = OpenIssues.action(:index)

def serve
  env = Rack::MockRequest.env_for("/issues?project=ecookbook")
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
  expected.last == '[[1,"Cannot print recipes","New"],[2,"Add ingredients categories","Assigned"],[3,"Error 281 when updating a recipe","New"],[7,"Issue due today","New"]]'
require_relative "request_loop"
time_requests(expected)
ActiveRecord::Base.connection_pool.disconnect!
