# frozen_string_literal: true

require "nokogiri"

from = Nokogiri::XML("<from><a note='yes'><b>hello</b></a></from>")
to = Nokogiri::XML("<to/>")
node = from.at_css("a")
child = node.child
attribute = node.attribute("note")
added = to.root.add_child(node)
GC.start
p [added == node, added.equal?(node), node.document == to, node.parent.name, node.path]
p [child.document == to, child.path, child.parent.equal?(node), attribute.parent.equal?(node), attribute.document == to]
p [from.to_xml, to.to_xml]
child.content = "Goodbye"
p [node.text, from.text, to.text]
p [node.unlink.equal?(node), node.parent, to.text]
n = Nokogiri::XML::Node.new("next", to)
n.content = "more"
to.root << n
n.add_previous_sibling(node)
p to.to_xml

def adjacent_text
  doc = Nokogiri::XML("<root/>")
  text = Nokogiri::XML::Text.new("one", doc)
  more = Nokogiri::XML::Text.new(" and two", doc)
  doc.root << text
  doc.root << more
  [doc.root.content, doc.to_xml, doc.root.children.size, text.content, more.content]
end

p adjacent_text
doc = Nokogiri::XML("<root><x class='a'>test</x></root>")
p doc.root.element_children.to_a.map(&:name)
p doc.at_css("x").dup.to_xml
p doc.dup.to_xml
