# frozen_string_literal: true

# Native Blood Motion overlay. This is rendered as vectors at full frame
# resolution, independently of the refractive camera and Bloodshot type.
require "blood_motion"
if ARGV.first == "--story"
  strip = BloodMotion::Story.new
  strip.shot(:imprint, seconds: 16)
  puts strip.json
  exit
end

s = BloodMotion::Scene.new(:imprint, background: "#000000")
paper = "#fce2bf"
ink = "#fa1425"

# Corner registration, copper-plate signature and the small cut ruby.
[34, 1566].each do |x|
  [34, 866].each do |y|
    s.line(x - 12, y, x + 12, y, color: paper, width: 2.2)
    s.line(x, y - 12, x, y + 12, color: paper, width: 2.2)
  end
end
s.group(x: 98, y: 90) do |mark|
  mark.path("M-31 -9 L-17 -22 H17 L31 -9 L0 23 Z", fill: ink)
  mark.path("M-31 -9 H-13 L0 23 Z", fill: "#9f001a")
  mark.path("M0 23 L13 -9 H31 Z", fill: "#c50718")
  mark.path("M-13 -9 L0 -22 L13 -9 Z", fill: "#fe6353")
  mark.path("M-31 -9 L-17 -22 L-13 -9 Z", fill: paper)
  mark.line(-31, -9, 31, -9, color: paper, width: 1.6)
end

# Index marks run at a slower rate than the moving stone. They complete
# exactly one revolution over the whole edit.
s.group(x: 1176, y: 416, rotate: s.tween(0, 360, ease: :linear)) do |dial|
  48.times do |n|
    dial.group(rotate: n * 7.5) do |tick|
      major = n % 6 == 0
      tick.line(0, -366, 0, major ? -343 : -359, color: major ? "#e72031" : "#9d1621", width: major ? 2.3 : 1.6)
    end
  end
end

# Film transport along the bottom trim, one notch for each second.
17.times do |n|
  x = 66 + n * 91.75
  s.line(x, 818, x, n % 4 == 0 ? 829 : 823, color: "#87302d", width: 1.7)
end
s.line(66, 817, 1534, 817, color: "#59201e", width: 1.4)
s.line(66, 817, s.tween(66, 1534, ease: :linear), 817, color: "#ef1028", width: 2.1)
s.circle(s.tween(66, 1534, ease: :linear), 817, 4, fill: paper)

puts s.to_blood
