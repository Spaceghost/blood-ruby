# frozen_string_literal: true
require "commonmarker"

# Run with Commonmarker 2.3.2 on both interpreters. Comrak emits some HTML
# attributes in hash iteration order. Sort only the two known attributes in
# the source position fixture, keeping all content and values intact.
def canonical_pre(html)
  html.gsub(/<pre lang="ruby" (data-sourcepos="[^"]+")>/, '<pre \\1 lang="ruby">')
end
cases = [
  "# Release 12\n\nA **fixed** issue\nwith *multiple* lines.\n",
  "> [!NOTE]\n> This change needs review.",
  "| ID | title |\n|:--|--:|\n| 7 | câble |\n",
  "- [x] Fix \n- [ ] Ship :rocket: ~~later~~",
  "hello\0world — こんにちは\n\n[manual](/docs) and www.example.org",
  "<script>alert('hi')</script>\n\n<b>hello</b>",
  "2. Issue [^1]\n3. Pull request\n\n[^1]: Updated.\n",
  "```ruby extra\nputs :hello\n```\n\n`x` or <https://example.org/>",
  "![logo](/logo.svg \"Reader\")\n\n---\n",
  "---\nsubject: bug\n---\n\n$10$ a^b^ ||detail|| :+1:\n",
  "αβ\\*\\[ foo\n    x\n\n    hello <world>\n"
]

redmine = {
  extension: {table: true, strikethrough: true, tagfilter: true, autolink: true, footnotes: true,
              header_ids: nil, tasklist: true, shortcodes: false, alerts: true},
  render: {unsafe: true, github_pre_lang: false, hardbreaks: false, tasklist_classes: true},
  parse: {}
}
more = {
  parse: {smart: true, relaxed_tasklist_matching: true},
  render: {hardbreaks: false, sourcepos: true, escape: true},
  extension: {header_ids: "x-", front_matter_delimiter: "---", superscript: true, spoiler: true, math_dollars: true}
}
off = {syntax_highlighter: nil}
cases.each do |text|
  p Commonmarker.to_html(text)
  p Commonmarker.to_html(text, options: redmine, plugins: off)
  p canonical_pre(Commonmarker.to_html(text, options: more, plugins: off))
  doc = Commonmarker.parse(text, options: redmine)
  p doc.walk.map { |node|
    [node.type, node.source_position.values, node.parent&.type, node.next_sibling&.type, node.previous_sibling&.type]
  }
  p doc.to_html(options: redmine, plugins: off)
  p doc.to_commonmark(options: redmine, plugins: off)
end
p Commonmarker.to_html(cases[7], plugins: {syntax_highlighter: {theme: ""}})
p Commonmarker.to_html(cases[0], options: {extension: {header_ids: nil}})
p Commonmarker.to_html("")
p Commonmarker.parse("").walk.map(&:type)

tree = Commonmarker.parse("# Hello\n\n[Docs](/help \"Guide\") and `code`\n")
GC.start
heading = tree.first_child
link = heading.next_sibling.first_child
p [heading.header_level, heading.first_child.string_content, link.url, link.title, link.to_html]
p [tree.first_child.parent.type, tree.last_child.last_child.string_content]
p [tree.last_child.previous_sibling.type, tree.walk.map(&:type)]
begin
  tree.string_content
rescue TypeError
  p :wrong_node_type
end
begin
  Commonmarker.to_html(1)
rescue TypeError
  p :wrong_text_type
end
