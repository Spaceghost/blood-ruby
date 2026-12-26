# Count primes up to and including 100,000.
limit = 100_000
prime = Array.new(limit + 1, true)
i = 2
count = 0
while i <= limit
  if prime[i]
    count += 1
    j = i * i
    while j <= limit
      prime[j] = false
      j += i
    end
  end
  i += 1
end
puts count
