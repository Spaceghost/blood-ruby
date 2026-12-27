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
