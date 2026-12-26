counts = Hash.new(0)
i = 0
while i < 200_000
  counts[i % 1009] += 1
  i += 1
end
# A weighted checksum detects misplaced or missing buckets.
sum = 0
counts.each { |k, v| sum += (k + 1) * v }
puts sum
