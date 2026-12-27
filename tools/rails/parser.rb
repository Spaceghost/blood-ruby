# frozen_string_literal: true
# Run unchanged under the app's Ruby and under Blood Ruby with the Prism
# adapter enabled. The only input is this checkout and the installed gems.
require "prism"
require "ripper"
require "digest"
require "rails/source_annotation_extractor"

def summarize(result)
  [result.success?, result.errors.map { |e| [e.type, e.location.start_line, e.message] },
   result.value.type, result.value.locals, result.comments.map { |c| [c.location.start_line, c.slice] }]
end

p [Prism::VERSION, Prism::AST_VERSION]
input = "x = 1\n# TODO: render café\nx += 2 # NOTE: number\nx"
["", input, "x = ", "def f(x) = x**2", "local ? 1 : 2", "array = [3.25, -2, 4r]"].each do |source|
  result = Prism.parse(source, filepath: "test.rb", line: 7, freeze: true)
  p [summarize(result), result.frozen?, result.value.frozen?]
  p [Prism.parse_success?(source), Prism.parse_failure?(source)]
  dump = Prism.dump(source)
  p [dump.encoding.name, Digest::SHA256.hexdigest(dump), summarize(Prism.load(source, dump))]
  p Prism.parse_comments(source).map { |c| [c.location.start_line, c.slice] }
  p Prism.lex(source).value.map { |t| [t.type, t.value, t.location.start_offset] }
  ast, tokens = Prism.parse_lex(source).value
  p [ast.type, tokens.map(&:type)]
end
# GCC and Clang may assign different node IDs to the two nested
# constructor calls for 2i. Compare the actual tree and loaded value.
imag = Prism.load("2i", Prism.dump("2i")).value.statements.body.first
p [imag.type, imag.numeric.type, imag.numeric.value, imag.value.to_s, imag.slice]
p Prism.parse("a", scopes: [[:a]]).value.statements.body.first.type
p Prism.parse("x", scopes: [Prism::Scope.new([:x], [])]).value.statements.body.first.type
p Prism.parse("'ok'", frozen_string_literal: true).value.statements.body.first.frozen?
p Prism.parse("__FILE__", filepath: "café.rb").value.statements.body.first.filepath
p Prism.parse("__LINE__", line: -1).value.location.start_line
p Prism.parse("def f(...); g(...); end", version: "current", partial_script: true, encoding: Encoding::UTF_8).success?
p Prism.parse("puts it", version: "3.3").success?
%w[thing Post empty? def user=].each do |name|
  p [name, Prism::StringQuery.local?(name), Prism::StringQuery.constant?(name),
     Prism::StringQuery.method_name?(name), Prism::StringQuery.keyword?(name)]
end

# Compare positions and tokens to CRuby's native Ripper. Its lex state
# for a comment can differ from Prism's translation even under CRuby.
p Ripper.lex(input).map { |pos, event, text, _| [pos, event, text] }
p Prism::Translation::Ripper.lex(input).map { |item| item.last.to_i }
p Ripper.sexp(input)
p Ripper.sexp("def f(x); x.to_s; end")
p Ripper.sexp("x =")
annotations = Rails::SourceAnnotationExtractor::ParserExtractor.new(/#\s*(TODO|NOTE):?\s*(.*)$/)
# TODO: load the issue title
_ignore = "# NOTE: string contents"
p annotations.annotations(__FILE__).map { |note| [note.line, note.tag, note.text] }
p [Prism.parse_file(__FILE__).success?, Prism.parse_file_success?(__FILE__),
   Prism.parse_file_failure?(__FILE__), Prism.parse_file_comments(__FILE__).size,
   Prism.lex_file(__FILE__).value.size, Prism.parse_lex_file(__FILE__).value[1].size]
p Prism.dump_file(__FILE__).bytesize
