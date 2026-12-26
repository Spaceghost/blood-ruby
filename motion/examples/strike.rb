# frozen_string_literal: true

require "blood_motion"

story = BloodMotion::Story.new
story.shot(:ruby_strike, seconds: 2, line: "Cut in Blood.", sound: :pop)

scene = BloodMotion::Scene.new(:ruby_strike, background: "#10070b")
y = scene.tween(-290, 415, to: 0.62, ease: :back)
tilt = scene.tween(-38, 0, to: 0.78, ease: :settle)
scene.line(0, 668, 1600, 668, color: "#741226", width: 2)
scene.circle(800, 670, scene.tween(0, 224, at: 0.44, to: 1),
             opacity: scene.tween(0.85, 0, at: 0.44, to: 0.9), fill: "#fb1237")
scene.group(x: 800, y: y, rotate: tilt) do |g|
  g.path("M-270 -82 L-146 -180 H146 L270 -82 L0 238 Z", fill: "#de0730")
  g.path("M-270 -82 L-126 -82 L0 238 Z", fill: "#88001d")
  g.path("M126 -82 L270 -82 L0 238 Z", fill: "#4b0212")
  g.path("M-126 -82 L0 -180 L126 -82 L0 238 Z", fill: "#ff3951")
  g.path("M-270 -82 L-146 -180 L-126 -82 Z", fill: "#ffa8a9")
  g.line(-270, -82, 270, -82, color: "#ffb29c", width: 4)
end

# Print a scene to add to scenes.blood or a story for story.json.
puts ARGV.first == "--scene" ? scene.to_blood : story.json
