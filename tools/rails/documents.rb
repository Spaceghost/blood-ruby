# frozen_string_literal: true

require "nokogiri"
require "stringio"

xml = <<~XML
<?xml version="1.0" encoding="UTF-8"?>
<feed xml:lang="en" xmlns:card="urn:issue"><card:title>A &amp; B</card:title>
  <item id="12" class="red chosen">Café 世界</item>
  <item id="17"><a>Ruby</a><![CDATA[!]]></item>
  <!-- done -->
</feed>
XML
doc = Nokogiri::XML(xml)
p [doc.class, doc.name, doc.type, doc.version, doc.encoding, doc.errors.size]
namespaces = doc.root.namespace_definitions.map { |ns| [ns.prefix, ns.href] }
p [doc.root.name, doc.root.type, doc.root.path, doc.root.line, namespaces]
p doc.xpath("//card:title").map(&:text)
p doc.at_xpath("//card:title").namespace.href
items = doc.css("item")
p [items.class, items.length, items.map(&:name), items.first.path, items.last.path]
p [doc.xpath("count(//item)"), doc.xpath("boolean(//item)"), doc.xpath("string(//item)")]
p doc.xpath("//item[@id=$n]", nil, { "n" => "17" }).map(&:text)
p doc.css("item.red.chosen").map(&:text)
p doc.css("item#x, item[id='17'] a").map(&:text)
p items.map { |n|
  attrs = n.attributes.map { |k, v| [k, v.value] }
  [n.name, attrs, n.parent.name, n.line, n.element_children.map(&:name)]
}
p items.map { |x| [x.keys, x.values, x["id"], x.key?("empty"), x.attribute("id").text] }
p items.first.next_element == items.last
p items.last.previous_element == items.first
p [items.first == doc.at_css("item"), items.first.equal?(doc.at_xpath("//item"))]
p [items.first.children.first.type, items.last.children.last.type, items.last.inner_html]
p [doc.root.lang, doc.root.children.map(&:type), doc.root.first_element_child.name, doc.root.last_element_child.name]
p [doc.root.namespaces, doc.collect_namespaces]
GC.start
p [items.first.text, items.last.text, items.to_xml]
p doc.to_xml
p Nokogiri::XML(StringIO.new(xml)).xpath("//item/@id").map(&:value)
begin
  Nokogiri::XML("<a></b>") { |c| c.strict }
rescue Nokogiri::XML::SyntaxError => e
  p e.class
end
begin
  doc.xpath("[")
rescue Nokogiri::XML::XPath::SyntaxError => e
  p e.class
end
p doc.xpath("//item")[0..1].map(&:text)
n = items.first
v = n.attribute("id")
a = v.child
n["id"] = "44"
p [n["id"], a.content]
n["data-author"] = "A & B"
n.remove_attribute("class")
n.content = 'mix < & "'
p n.to_xml
p n.remove.name
p [doc.xpath("//item").length, n.parent, n["id"]]
doc.root << n
p doc.css("item").map(&:text)

# A mail renderer replaces libxml2's HTML default doctype. Keep the
# detached wrapper alive across a second declaration and a collection.
page = Nokogiri::HTML4("<html><body>Example</body></html>")
old = page.internal_subset
p [old.class, old.name, old.parent == page, old.external_id, old.system_id]
p [old.remove.equal?(old), old.parent, page.internal_subset, old.name]
p [old.unlink.equal?(old), old.parent]
fresh = page.create_internal_subset("html", nil, nil)
p [fresh.class, fresh.name, page.internal_subset.equal?(fresh), fresh.parent == page]
p [fresh.external_id, fresh.system_id]
p page.to_html
begin
  page.create_internal_subset("second", nil, nil)
rescue RuntimeError => e
  p [e.class, e.message]
end
xml = Nokogiri::XML("<root><n>a</n></root>")
subset = xml.create_internal_subset("root", "public-ref", "urn:example:local")
p [subset.name, subset.external_id, subset.system_id]
p xml.to_xml
p subset.to_xml
subset.unlink
GC.start
p [subset.name, subset.external_id, subset.system_id, xml.to_xml]
p [old.name, old.parent, fresh.name, page.to_html]
# Rails passes a handler for ordinary selectors too. A nested selector
# generates a union of self and descendant XPath expressions.
doc = Nokogiri::HTML4("<html><body><span id='xx' title='a'>Hi</span><span id='v2' title='b'>Bye</span></body></html>")
class CssFilters
  def match(nodes, attr, matcher)
    nodes.select { |node| node[attr] =~ Regexp.new(matcher) }
  end
  def vowel(nodes)
    nodes.first["title"] == "a"
  end
end
handler=CssFilters.new
p doc.css("span",handler).map(&:text)
p doc.css("span[title='b']",handler).map(&:text)
p doc.css(%q{span:match('id', 'v[0-9]+')},handler).map(&:text)
p doc.css("span:vowel",handler).map(&:text)
p doc.xpath(%q{//span[nokogiri:match(.,'id','x')]},handler).map(&:text)
p doc.xpath(%q{//span[@id='nokogiri:match(x)']},handler).map(&:text)
p doc.css("body").css(%q{span:match('id', 'xx|v2')},handler).map(&:text)
p doc.css("body").css(%q{span:match('id', '(?-mix:v[0-9])')},handler).map(&:text)
