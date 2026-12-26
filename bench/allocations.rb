# Retain a small ring of live arrays while replacing older entries.
ring = Array.new(128)
i = 0
while i < 150_000
  ring[i % 128] = [i, i + 1, i + 2]
  i += 1
end
puts ring.inject(0) { |sum, row| sum + row[1] }
