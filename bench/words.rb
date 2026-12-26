sentence = "Ruby makes strings easy and Ruby makes blocks easy"
counts = Hash.new(0)
10_000.times do
  sentence.downcase.split.each { |word| counts[word] += 1 }
end
puts counts.keys.sort.map { |key| "#{key}=#{counts[key]}" }.join(",")
