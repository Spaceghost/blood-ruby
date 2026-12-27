# frozen_string_literal: true

require "active_support/all"
require "active_model"
class Issue
  include ActiveModel::Model
  attr_accessor :subject
  validates :subject, presence: true
end
issue = Issue.new(subject: " ")
before = issue.valid?
issue.subject = "  Missing   entry  ".squish
p [Rails.version, before, issue.valid?, issue.subject, Issue.model_name.param_key]
p ["TimeEntry".tableize, "issue_categories".classify, "assigned_to_id".titleize]
cache = ActiveSupport::Cache::MemoryStore.new
seen = []
listener = ActiveSupport::Notifications.subscribe("save.issue") { |*args| seen << args.last[:id] }
ActiveSupport::Notifications.instrument("save.issue", id: 17) { cache.write("issue", issue.subject) }
ActiveSupport::Notifications.unsubscribe(listener)
p [seen, cache.fetch("issue") { "miss" }, cache.delete("issue"), cache.read("issue")]

zone = Time.find_zone!("Pacific Time (US & Canada)")
p [zone.at(1735689600).to_s, zone.at(1751328000).to_s]

require "action_dispatch"
env = Rack::MockRequest.env_for("/issues/1?sort=updated_on&filters[status]=open")
request = ActionDispatch::Request.new(env)
p [request.request_method, request.path, request.query_parameters["filters"]["status"]]
require "active_record"
require "active_job"
p [ActiveRecord::VERSION::STRING, ActiveRecord::Type::Integer.new.cast("42"),
   ActiveRecord::Type::Boolean.new.cast("off"), ActiveJob::VERSION::STRING]
