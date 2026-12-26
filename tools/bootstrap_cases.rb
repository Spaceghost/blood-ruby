# frozen_string_literal: true

# Extract data from CRuby's bootstrap tests without loading the runner or
# evaluating the test files. Each accepted assertion has a literal expected
# String and a literal Ruby program. Keep input bytes exact, including NULs.
require "base64"
require "json"
require "prism"

root = ARGV.fetch(0)
suites = %w[literal attr class method block proc flow exception jump massign]
suites.each do |suite|
  path = File.join(root, "bootstraptest", "test_#{suite}.rb")
  tree = Prism.parse_file(path)
  abort "Cannot parse #{path}" unless tree.success?
  tree.value.statements.body.each do |node|
    next unless node.is_a?(Prism::CallNode) && node.name == :assert_equal && node.receiver.nil?
    expected, source = node.arguments.arguments
    next unless [expected, source].all? { |arg| arg.is_a?(Prism::StringNode) }
    puts JSON.generate(suite: suite, line: node.location.start_line,
                       expected: Base64.strict_encode64(expected.unescaped),
                       source: Base64.strict_encode64(source.unescaped))
  end
end
