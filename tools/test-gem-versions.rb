# frozen_string_literal: true

# Compare the public API against the host's RubyGems without consulting a
# registry, executing a gemspec or requiring a network connection.
require "open3"
require "rbconfig"
require "tmpdir"

program = <<~'RUBY'
  require "rubygems"
  require "rubygems/version"
  require "rubygems/requirement"
  versions = %w[0 0.0 0.0.0.a 0.pre.0 0.2.0 1 1.0 1.0.0 1.0.0.a.0 1.a 1.a.0.b
                1.0.a.1 1.0-rc1 1.01 1.1.2 1.2 1.2.0-rc.4 1.2.0 1.2.3
                1.3.0.pre 1.3.0 1.10.1 2.0.0.rc1 2.0 2.1 7.2.4 8.1.4.1
                123456789012345678901234567890.0.1].map { |v| Gem::Version.new(v) }
  versions.each do |v|
    p [v.to_s, v.segments, v.canonical_segments, v.release.to_s, v.bump.to_s, v.prerelease?]
    versions.each do |other|
      p [v.to_s, other.to_s, v <=> other, v == other, v.eql?(other), v < other, v > other]
    end
  end
  rules = [[], ["~> 1"], ["~> 1.0"], ["~> 1.2"], ["~> 1.2.0"], ["~> 1.0.a"],
           ["~> 0.2.0"], ["= 1"], ["!= 1.2.0"], [">= 1", "< 2"], ["> 1.2.0-rc.4"],
           ["<= 1.2.0"], ["~> 7.2", ">= 7.2.4"], ["< 2.0.0.pre", "!= 1.2"]]
  rules.each do |list|
    rule = Gem::Requirement.new(*list)
    p [list, rule.to_s, rule.none?, rule.prerelease?, rule.exact?, rule.specific?]
    versions.each { |v| p [rule.to_s, v.to_s, rule.satisfied_by?(v)] }
  end
  rules.each do |a|
    rules.each { |b| p [a, b, Gem::Requirement.new(*a) == Gem::Requirement.new(*b)] }
  end
  ["v1.2", "1.2.", "..", "1.2_3", "1..1", ".7", "1.-oops", "1 2", "1..", "1."].each do |s|
    begin
      Gem::Version.new(s)
      p [s, :accepted]
    rescue => error
      p [s, error.class]
    end
  end
RUBY
exe = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
Dir.mktmpdir("blood-ruby-gem-api") do |dir|
  file = File.join(dir, "cases.rb")
  File.write(file, program)
  reference, actual = [[RbConfig.ruby, "--disable-gems"], [exe]].map do |args|
    result, error, status = Open3.capture3(*args, file)
    abort "#{args.first} exited with #{status}\n#{error}" unless status.success?
    result.lines
  end
  abort "different result lengths #{reference.size} != #{actual.size}" unless reference.size == actual.size
  reference.each_with_index do |line, i|
    abort "line #{i + 1}: expected #{line}received #{actual[i]}" unless line == actual[i]
  end
  puts "#{actual.size} version and requirement observations matched RubyGems"
end
