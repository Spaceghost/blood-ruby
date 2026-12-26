# frozen_string_literal: true

# The portable API must behave the same inside the interpreter and in
# installed CRuby and FFI extensions. nil requests a Rails fallback.
require "blood_ruby/inflector"
f = BloodRuby::Inflector
checks = [
  [f.indent("x\n\n\té\n z\n", 2, nil, false), "\t\tx\n\n\t\t\té\n\t\t z\n"],
  [f.indent("ok\n\n\r\n", 1, ">", true), ">ok\n>\n>\r\n"],
  [f.indent("a", 300, " ", true), " " * 300 + "a"],
  [f.indent("a", 2, "\\", true), nil],
  [f.indent("a", 2, "  ", false), nil],
  [f.indent("a", 1025, " ", false), nil],
  [f.indent("a", 2, "\0", true), nil],
  [f.indent("", 2, nil, true), nil],
  [f.indent("\n\n", 2, nil, false), nil],
  [f.indent("abc".b, 2, nil, false), nil],
  [f.dasherize("a_b_c"), "a-b-c"],
  [f.remove("aaa:1.1.1", ".1"), "aaa:1"],
  [f.remove("test", ""), nil],
  [f.remove("abc", :a), nil],
  [f.truncate("🎆étude", 5), "🎆é..."],
  [f.truncate("漢字語", 3), "漢字語"],
  [f.truncate_bytes("é tool box", 8), "é to…"],
  [f.html_escape_once("<ruby> &amp; &#x26; &x2;"), "&lt;ruby&gt; &amp; &#x26; &amp;x2;"],
  [f.inflect_number("Album::Person", true, true), "Album::People"],
  [f.inflect_number("issue_queries", false, true), "issue_query"],
  [f.inflect_number("fish", true, true), "fish"],
  [f.inflect_number("fish", true, false), "fishes"],
  [f.inflect_number("Édition", true, true), nil],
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
  [f.tidy_bytes("€ and \x93curly\x94", false), "€ and “curly”"],
  [f.tidy_bytes("\x80\x81", true), "€�"],
  [f.tidy_bytes("é", true), "Ã©"],
  [f.tidy_bytes("é", false), "é"],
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
  [f.truncate_bytes("éclair", 5), "é…"],
  [f.truncate_bytes("日x語言", 5), "…"],
  [f.truncate_bytes("ok👩🏽‍💻hello", 12), "ok…"]
]
checks.each do |pair|
  raise "component mismatch #{pair.inspect}" unless pair[0] == pair[1]
end
puts "#{checks.length} component checks passed"
