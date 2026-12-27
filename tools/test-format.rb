# frozen_string_literal: true

# Generate values on the reference engine so a PRNG change cannot change
# the comparison. Each engine runs the same Ruby program independently.
require "rbconfig"

binary = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
random = Random.new(411)
numbers = [0.0, -0.0, 0.00001, 0.0001, 1.0, -1.0, 1.5, 2.5, 1.225, 1.015, 2.675, 9.995,
           99.9999, 999_999.5, 9.999999e-5, 1.0e20, -1.0e-100, Float::MAX, Float::MIN, 5.0e-324]
numbers += Array.new(250) { [random.rand(1 << 64)].pack("Q>").unpack1("G") }.select(&:finite?)
numbers += Array.new(150) { random.rand(-10_000..10_000) / 1000.0 }
integers = [0, 1, -1, 7, -8, -12, 16, -255, -256, (1 << 63) - 1, -(1 << 63), (1 << 80) + 85, -(1 << 80)]
integers += Array.new(60) { random.rand(-(1 << 234)..(1 << 234)) }

program = <<~'RUBY'
  def compare(values, flags, codes)
    values.each_with_index do |value, i|
      flags.each do |pattern|
        codes.each do |code|
          format = pattern + code
          begin
            rendered = format % value
          rescue => error
            rendered = error.class.name
          end
          puts "#{i} #{format} <#{rendered}>"
        end
      end
    end
  end
  floats = FLOAT_VALUES + [Float::INFINITY, -Float::INFINITY, Float::NAN]
  compare(floats, ["%", "%.0", "%+#12.2", "%-14.4", "%010", "% 9.1", "%#.8", "%.14", "%.15", "%.16", "%.17", "%.24"],
          %w[f e E g G a A])
  compare(INTEGER_VALUES, ["%", "%.0", "%+.0", "%#018", "% #18.6", "%-#12", "%#8.0", "%#015.9", "%-+20.18"],
          %w[d i u x X o b B])
RUBY
program = program.sub("FLOAT_VALUES", numbers.inspect).sub("INTEGER_VALUES", integers.inspect)

def probe(command, program)
  rows = IO.popen([*command, "-e", program], &:readlines)
  abort "Formatting probe failed on #{command.first}" unless $?.success?
  rows
end

expected = probe([RbConfig.ruby, "--disable-gems"], program)
actual = probe([binary], program)
abort "expected #{expected.size} rows, got #{actual.size}" unless expected.size == actual.size && !expected.empty?
bad = expected.each_index.reject { |i| expected[i] == actual[i] }
bad.first(10).each do |i|
  index, format = expected[i].split(" ", 3)
  value = (format.end_with?(*%w[f e E g G a A]) ? numbers : integers)[index.to_i]
  warn "#{value.inspect} expected #{expected[i].chomp}, got #{actual[i].chomp}"
end
abort "#{bad.size}/#{expected.size} formatting comparisons failed" unless bad.empty?
puts "#{expected.size} integer, decimal and hexadecimal format comparisons passed"
