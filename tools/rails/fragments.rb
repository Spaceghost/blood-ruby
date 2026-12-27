# frozen_string_literal: true

require "nokogiri"

html = '<html><body><article><h1 class="title">Welcome &amp; go</h1><p>First <strong>paragraph</strong>.</p><p>Second</p></article></body></html>'
d = Nokogiri::HTML4(html)
p [d.class, d.name, d.type, d.css("h1.title").text, d.at_css("p").inner_html, d.at_xpath("//strong").ancestors.map(&:name)]
p d.css("article > p").map(&:text)
p d.css("article > p:last-child").first.text
p d.to_html
fragment = Nokogiri::HTML4.fragment("<p>Red <a href=\"/issues/1\">issue #1</a></p> <p class='strong'>café</p><!--guest-->")
p [fragment.class, fragment.children.map(&:name), fragment.children.map(&:type)]
p [fragment.text, fragment.to_html]
p [fragment.css("a").length, fragment.at_css(".strong").text, fragment.xpath(".//a").first["href"]]
a = fragment.at_css("a")
a["data-link"] = "hello & goodbye"
a.add_class("code")
p [a.classes, a.attributes["href"].name, a.attribute("href").value, a.to_html]
a.unlink
GC.start
p [fragment.to_html, a.to_html]
fragment.children.first.add_child(a)
p fragment.to_html
p Nokogiri::HTML4.fragment("Two <br>lines").to_html
xml = Nokogiri::XML.fragment("<a id=\"1\"/><b/>")
p [xml.children.map(&:name), xml.to_xml]
