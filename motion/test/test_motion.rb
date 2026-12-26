# frozen_string_literal: true

require "blood_motion"

def invalid
  yield
  raise "accepted invalid input"
rescue ArgumentError
  true
end

shot = BloodMotion::Story.new
invalid { shot.json }
label = "A & B".dup
shot.shot(:spark, seconds: 1.01, line: label, sound: :sweep)
label << " changed"
shot.shot(:symbol, seconds: 1, join: :clock)
shot.shot("outro", seconds: 1.08, line: "<Ruby>")
raise "grid" unless shot.shots.map { |s| s.end_frame } == [31, 61, 94]
raise "clock" unless shot.shots.map { |s| s.duration_ms } == [1033, 1000, 1100]
raise "round trip" unless BloodMotion::Story.parse(shot.json).json == shot.json
raise "escape" unless shot.webvtt == "WEBVTT\n\n00:00:00.000 --> 00:00:01.033\nA &amp; B\n\n00:00:02.033 --> 00:00:03.133\n&lt;Ruby&gt;\n\n"
shot.shots.clear
raise "private timeline" unless shot.shots.size == 3
invalid { shot.shot(:"Upper", seconds: 3) }
invalid { shot.shot(:scene, seconds: 0.9) }
invalid { shot.shot(:scene, seconds: 601) }
invalid { shot.shot(:scene, seconds: 2, join: :bad) }
invalid { shot.shot(:scene, seconds: 2, sound: :bad) }
invalid { shot.shot(:scene, seconds: 2, line: 4) }
invalid { BloodMotion::Story.parse('[{"scene":"test","seconds":3,"typo":true}]') }
invalid { BloodMotion::Story.parse('[]') }
["../user.wav", "/root.wav", "x/../foo.wav", "clip.mp3", "C:\\clip.wav"].each do |file|
  invalid { shot.shot(:scene, seconds: 3, wav: file) }
end
shot.shot(:voice, seconds: 3, wav: "audio/clip.wav")
invalid { shot.webvtt }
scene = BloodMotion::Scene.new(:cut)
ease = scene.tween(-10, 320, at: 0.1, to: 0.8, ease: :cubic)
scene.group(x: ease) { |g| g.circle(100, 400, 30, fill: "#ff2954") }
code = scene.to_blood
raise "missing ease" unless code.include?("motion.ease_at(.CubicInOut")
raise "missing transform" unless code.include?("translate($m0 ")
invalid { BloodMotion::Scene.new("x()") }
invalid { scene.path("M0 0' /><script>", fill: "#ffffff") }
invalid { scene.circle(0, 0, 20, fill: "#abc123'") }
invalid { scene.tween(0, 1, at: 0.5, to: 0.5) }
invalid { scene.tween(0, 1, ease: :bad) }
invalid { scene.line(0, "x", 3, 4, color: "#ff2222") }
puts "Blood Motion #{BloodMotion::VERSION} checks passed"
