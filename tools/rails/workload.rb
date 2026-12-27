# Run exactly the same code against the same files with either interpreter.
# Loading, warmup, verification and printing happen outside the hot timer.
case ARGV[0]
when "permissions"
  require "redmine/access_control"
  Redmine::AccessControl.map do |map|
    map.project_module :issue_tracking do |issues|
      issues.permission :view_issues, { issues: [:index, :show], journals: [:index] }, read: true
      issues.permission :edit_issues, { issues: [:edit, :update] }, require: :member
      issues.permission :delete_issues, { issues: [:destroy] }, require: :member
      issues.permission :add_issue_notes, { journals: [:new, :create] }, require: :loggedin
    end
    map.permission :view_projects, { projects: [:index, :show] }, public: true, read: true
  end

  def workload
    access = Redmine::AccessControl
    [access.allowed_actions(:view_issues), access.allowed_actions(:add_issue_notes),
     access.allowed_actions(:unknown), access.read_action?(:view_projects),
     access.read_action?(:delete_issues), access.available_project_modules]
  end
when "diff"
  require "redmine/string_array_diff/diffable"
  require "redmine/string_array_diff/diff"
  BEFORE = %w[issue 1 status new assigned to editor tracker bug revision 3 due today]
  AFTER = %w[issue 1 status open assigned to author tracker bug priority high revision 4 due today]

  def workload
    old = BEFORE.dup
    old.patch(old.diff(AFTER))
  end
when "text"
  require "active_support/core_ext/string/filters"
  require "active_support/core_ext/string/strip"
  NOTE = "    Bug 42\n      the     project  \n    has\tchanged.\n\n"

  def workload
    [NOTE.strip_heredoc, NOTE.squish]
  end
when "keys"
  require "active_support/core_ext/hash/keys"
  # Use an ordinary issue payload with two levels of nested custom fields.
  # Read a real subject without evaluating ERB or deserializing fixture YAML.
  subject = File.read("test/fixtures/issues.yml").lines.find { |line| line.start_with?("  subject: ") }
  ISSUE = { id: 17, subject: subject.strip.delete_prefix("subject: "),
            tracker: { name: "Bug", active: true },
            fields: [{ name: "priority", value: 3 }, { name: "labels", values: ["ruby", "雪"] }] }
  def workload
    text = ISSUE.deep_stringify_keys
    symbols = text.deep_symbolize_keys
    [text.keys, text["fields"].last.keys, symbols.keys, symbols[:tracker].keys,
     symbols[:subject], symbols == ISSUE]
  end
when "grouping"
  require "active_support/core_ext/array/grouping"
  ISSUES = (1..14).to_a

  def workload
    [ISSUES.in_groups_of(4), ISSUES.in_groups_of(5, false)]
  end
when "inflector"
  require "active_support/inflector"
  def workload
    ["IssueCustomField".underscore, "TimeEntry".tableize,
     "issue_categories".classify, "assigned_to_id".titleize]
  end
when "concern"
  require "active_support/concern"
  module Labeled
    extend ActiveSupport::Concern
    included do
      attr_accessor :subject
    end
    class_methods do
      def prefix
        "Issue"
      end
    end
    def label
      "#{self.class.prefix} ##{@id} - #{subject}"
    end
  end
  class Ticket
    include Labeled
    def initialize(id, title)
      @id = id
      self.subject = title
    end
  end

  def workload
    Ticket.new(42, "Test the runtime").label
  end
else
  raise "unknown workload"
end

expected = workload
raise "wrong patch" if ARGV[0] == "diff" && expected != AFTER
p expected
rounds = ARGV[1].to_i
repetitions = ARGV[2].to_i
if rounds > 0
  10.times { workload }
  # One Linux main-thread CPU reading per entire set of warmed loops.
  # Keep both procfs reads and any printing outside the wall timer.
  samples = []
  cpu = File.read("/proc/self/schedstat").to_i if ARGV[3] == "cpu"
  rounds.times do
    result = nil
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    repetitions.times { result = workload }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
    raise "changed answer" unless result == expected
    samples << elapsed
  end
  cpu = File.read("/proc/self/schedstat").to_i - cpu if cpu
  samples.each { |ns| puts ns }
  puts "cpu #{cpu}" if cpu
end
