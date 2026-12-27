# frozen_string_literal: true

require "active_support/all"
record = {id: 17, subject: "  Missing    time entry ", fields: [{name: "status", value: "open"}]}
copy = record.deep_dup.with_indifferent_access
copy[:fields].first[:value] = "closed"
p [ActiveSupport::VERSION::STRING, copy["id"], copy[:subject].squish,
   record[:fields].first[:value], copy.dig("fields", 0, "value")]
p [2.days.in_hours, (Date.new(2024, 1, 31) + 1.month).to_s, [nil, false, "", 0, "yes"].compact_blank]
encoded = ActiveSupport::JSON.encode(record)
p [ActiveSupport::JSON.decode(encoded)["id"], ERB::Util.html_escape("<a&>").to_s,
   {search: {id: 10, sort: "date"}}.to_query]
