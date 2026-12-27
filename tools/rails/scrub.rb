# frozen_string_literal: true

require "loofah"

docs = [
  "<p>simple <b>markup</b> with &amp; text</p>",
  "<div><script>hi</script><aside>notes</aside></div>",
  "<p>Été <a title='home' href='/issues/1'>details</a></p>",
  "<article><strong>news</strong><br>more <!--draft--></article>"
]
docs.each do |html|
  p Loofah.html4_fragment(html).scrub!(:strip).to_html
  p Loofah.html4_fragment(html).scrub!(:prune).to_html
end
