# Mandelbrot escape counts over a fixed grid.
total = 0
row = 0
while row < 80
  cy = row * 0.025 - 1.0
  col = 0
  while col < 120
    cx = col * 0.025 - 2.0
    x = 0.0
    y = 0.0
    n = 0
    while n < 40 && x * x + y * y < 4.0
      next_x = x * x - y * y + cx
      y = 2.0 * x * y + cy
      x = next_x
      n += 1
    end
    total += n
    col += 1
  end
  row += 1
end
puts total
