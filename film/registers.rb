# frozen_string_literal: true

# The animated pad behind the bytecode shot is a native Blood Motion scene.
# Its centre is (720, 270) in the Bloodshot 960 x 540 composition.
require "blood_motion"

if ARGV.first == "--story"
  story = BloodMotion::Story.new
  story.shot(:registers, seconds: 4)
  puts story.json
  exit
end

s = BloodMotion::Scene.new(:registers, background: "#0c0507")
red = "#fe142d"
cream = "#fff0cf"

# Register guide lines and alternating printer's marks.
21.times do |i|
  x = i * 80
  s.line(x, 0, x, 900, color: "#301116", opacity: 0.66)
  s.line(x, 77, x, 91, color: "#913433")
  s.line(x, 819, x, 833, color: "#913433")
end
11.times do |i|
  y = 50 + i * 80
  s.line(0, y, 1600, y, color: "#451116", opacity: 0.55)
end
[80, 1520].each do |x|
  [85, 825].each do |y|
    s.line(x - 18, y, x + 18, y, color: cream, width: 2)
    s.line(x, y - 18, x, y + 18, color: cream, width: 2)
  end
end

# Mechanical iris. Each blade travels in a radial coordinate system.
turn = s.tween(-90, 0, to: 0.56, ease: :settle)
iris = s.tween(0.04, 1, to: 0.43, ease: :settle)
s.group(x: 1200, y: 450, scale: iris, rotate: turn) do |hub|
  hub.circle(0, 0, 315, fill: "#530813")
  hub.circle(0, 0, 312, fill: "#100507")
  blade = hub.tween(0.42, 1, at: 0.46, to: 0.71, ease: :snap)
  24.times do |i|
    hub.group(rotate: i * 15, scale: blade) do |g|
      g.path("M0 -305 L58 -290 L18 -250 L-22 -260 Z", fill: i % 3 == 0 ? red : "#880518")
      g.line(0, -318, 0, i % 3 == 0 ? -370 : -331, color: i % 3 == 0 ? cream : red, width: 2)
      g.line(0, -249, 0, -234, color: red, width: 2)
    end
  end
  hub.circle(0, 0, 215, fill: "#820416")
  hub.circle(0, 0, 208, fill: "#160208")
  out = hub.tween(1, 0.01, at: 0.41, to: 0.57, ease: :cubic)
  hub.group(scale: out) do |g|
    g.path("M-172 -60 L-87 -122 H87 L172 -60 L0 157 Z", fill: "#cf0a29")
    g.path("M-172 -60 H-80 L0 157 Z", fill: "#690214")
    g.path("M172 -60 H80 L0 157 Z", fill: "#450215")
    g.path("M-80 -60 L0 -122 L80 -60 Z", fill: "#ffa195")
    g.path("M-172 -60 L-87 -122 L-80 -60 Z", fill: cream)
    g.line(-172, -60, 172, -60, color: cream, width: 3)
  end
  hub.circle(0, 0, hub.tween(1, 198, at: 0.5, to: 0.61, ease: :snap), fill: red)
end

# The three opcodes are keyed to these input contacts in announce.rb.
3.times do |i|
  y = 450 + (i - 1) * 90
  from = 0.135 + i * 0.088
  s.line(625, y, 725, y, color: "#811022", width: 3)
  s.line(725, y, 825, 450, color: "#811022", width: 3)
  s.line(825, 450, 972, 450, color: "#811022", width: 3)
  x = s.tween(625, 775, at: from, to: from + 0.1, ease: :cubic)
  z = s.tween(y, 450, at: from, to: from + 0.1, ease: :cubic)
  radius = s.tween(10, 0, at: from + 0.082, to: from + 0.1)
  s.circle(x, z, radius, fill: cream)
  s.circle(625, y, s.tween(1, 7, at: from, to: from + 0.069), fill: red)
end
s.line(751, 450, s.tween(751, 991, at: 0.37, to: 0.54), 450, color: cream, width: 6)
puts s.to_blood
