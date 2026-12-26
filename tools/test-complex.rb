# frozen_string_literal: true

# Compare mixed arithmetic, result types and exceptions to the host CRuby.
require "rbconfig"
binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
program = <<~'RUBY'
  scalars = [0, 1, -1, 2, 1r/3, 2r, 0.0, -0.0, 1.5, -1.5]
  numbers = [1, -1, 2r, 0.0, -0.0, 0, 0r, 1.5, 1r/3].map { |x| Complex(x) }
  numbers += [1i, -1i, -0.0i, 2ri, 1+0.0i, 1+2i, 1-2i, -2-2i, 1.5-2i, 3+2.0i, 1r+0ri, Complex(1r/3,2r/5), Complex(1.5,2r), Complex(1.5,-1.5), Complex(0.0, 0.0)]

  def output(x)
    if x.is_a?(Complex)
      return x.rect.map { |part| output(part) }
    elsif x.is_a?(Float) && x.finite? && x != 0
      # Keep true signed zeros. Allow for small floating point differences
      # in trigonometric operations and division on different targets.
      return x.abs < 1.0e-12 ? 0.0 : x.round(11)
    end
    x
  end

  (numbers + scalars).each do |a|
    (scalars + numbers).each do |b|
      next unless a.is_a?(Complex) || b.is_a?(Complex)
      [:+, :-, :*, :/, :quo, :fdiv, :==, :eql?, :<=>].each do |op|
        begin
          value = output(a.send(op, b))
        rescue => e
          value = e.class
        end
        p [a, op, b, value]
      end
    end
    next unless a.is_a?(Complex)
    [-3, -2, -1, 0, 1, 2, 3, 2r, 2.0, 0.5, 0.0].each do |b|
      begin
        value = output(a ** b)
      rescue => e
        value = e.class
      end
      p [a, :**, b, value]
    end
  end
RUBY

def probe(command, program)
  rows = IO.popen([*command, "-e", program], &:readlines)
  abort "Complex probe failed on #{command.first}" unless $?.success?
  rows
end

expected = probe([RbConfig.ruby, "--disable-gems"], program)
actual = probe([binary], program)
abort "expected #{expected.size} rows, got #{actual.size}" unless expected.size == actual.size && !expected.empty?
bad = expected.each_index.reject { |i| expected[i] == actual[i] }
bad.first(8).each { |i| warn "Expected #{expected[i].chomp}, got #{actual[i].chomp}" }
abort "#{bad.size}/#{expected.size} Complex comparisons failed" unless bad.empty?
puts "#{expected.size} mixed Complex arithmetic comparisons passed"
