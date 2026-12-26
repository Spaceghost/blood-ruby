# frozen_string_literal: true

# The portable API must behave the same inside the interpreter and in
# installed CRuby and FFI extensions. nil requests a Rails fallback.
require "blood_ruby/inflector"
f = BloodRuby::Inflector
checks = [
  [f.underscore("API::ProjectID"), "api/project_id"],
  [f.camelize("issue/custom_field", true), "Issue::CustomField"],
  [f.camelize("issue/custom_field", false), "issue::CustomField"],
  [f.parameterize("  Update ISSUE_22! ", "-", false), "update-issue_22"],
  [f.parameterize("Montréal", "-", false), nil],
  [f.parameterize("two words", "_", true), "two_words"],
  [f.parameterize("abc".b, "-", false), nil],
  [f.humanize(" author_name_id", true, false), "Author name"],
  [f.humanize("post_id", false, true), "post id"],
  [f.titleize("admin::XMLParser_id", false), "Admin/Xml Parser"],
  [f.blank?("　 "), true],
  [f.blank?("à"), false],
  [f.squish("\n  ø\t  血　語\n"), "ø 血 語"],
  [f.squish(" a \t b ".b).encoding.name, "ASCII-8BIT"],
  [f.strip_heredoc("  x\n    y\n".freeze).frozen?, true],
  [f.xml_name("http-equiv"), "http-equiv"],
  [f.xml_name("4 bad"), nil],
  [f.json_escape("å<&>"), "å\\u003c\\u0026\\u003e"],
  [f.truncate_words("Zero  一 two", 2), "Zero  一..."],
  [f.truncate_words("  skip", 2), nil],
  [f.truncate_bytes("hello world", 6), "hel…"],
  [f.truncate_bytes("a\r\nline", 5), "a…"],
  [f.truncate_bytes("éclair", 5), nil]
]
checks.each do |pair|
  raise "component mismatch #{pair.inspect}" unless pair[0] == pair[1]
end
puts "#{checks.length} component checks passed"
