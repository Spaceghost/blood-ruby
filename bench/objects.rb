class Counter
  attr_reader :value

  def initialize(start)
    @value = start
  end

  def tick(step)
    @value += step
  end
end

c = Counter.new(7)
i = 0
while i < 250_000
  c.tick(i % 13)
  i += 1
end
puts c.value
