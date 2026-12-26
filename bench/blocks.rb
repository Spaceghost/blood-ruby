values = Array.new(100_000) { |i| i % 101 }
squares = values.select { |x| x % 3 == 0 }.map { |x| x * x }
puts squares.inject(0) { |sum, x| sum + x }
