# frozen_string_literal: true

# A fresh, private database exercises schema changes and association writes
# without touching the Redmine checkout.
require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:", timeout: 1000)

class Project < ActiveRecord::Base
  has_many :issues
end

class Issue < ActiveRecord::Base
  belongs_to :project
  validates :subject, presence: true
end

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:projects) { |t| t.string :name, null: false }
  create_table(:issues) do |t|
    t.references :project, null: false, foreign_key: true
    t.string :subject, null: false
    t.integer :priority, default: 1
    t.boolean :closed, default: false
  end
end

project = Project.create!(name: "Ruby")
issue = project.issues.create!(subject: "Revue café", priority: 3)
project.issues.create!(subject: "Feature")
p [issue.persisted?, issue.project.name, Issue.count, project.issues.order(:priority).pluck(:subject)]
p Issue.where(priority: 1..5, closed: false).joins(:project).where(projects: { name: "Ruby" }).order(:id).pluck(:id, :subject, :closed)
Issue.transaction do
  issue.update!(closed: true)
  raise ActiveRecord::Rollback
end
p [issue.reload.closed?, project.issues.where(closed: false).sum(:priority), Issue.new.valid?]
ActiveRecord::Base.connection_pool.disconnect!
