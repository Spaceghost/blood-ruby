# Blood Motion for Ruby

Build an animated SVG scene and a frame-aligned storyboard from Ruby. This
independent gem targets [Blood Motion](https://github.com/alexanderop/blood-motion)
and can share its edit with [Bloodshot](../gem/README.md). The Ruby code runs
on CRuby 3.1+ and blood-ruby. It uses the host's JSON library.

```sh
gem install blood-motion
blood-motion-rb --demo
blood-motion-rb --scene
```

On blood-ruby use `blood-ruby gem install blood-motion` and
`blood-ruby gem exec blood-motion-rb --demo`.

## Render a two-second shot

Install [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23),
Python 3.9+ and FFmpeg with libx264, AAC and ffprobe. Generate an independent
project using the [tested starter revision](https://github.com/Spaceghost/blood-motion/commit/a240b75dfe06d38e89752aabc77ebbd3565b51e5).
The starter and its art are separate from this gem.

```sh
git clone https://github.com/Spaceghost/blood-motion.git starter
git -C starter checkout a240b75dfe06d38e89752aabc77ebbd3565b51e5
python3 starter/skills/blood-motion/scripts/new.py cut
cd cut
blood-motion-rb --scene >> scenes.blood
blood-motion-rb --demo > story.json
blood-motion-rb --check story.json
python3 render.py draft
python3 render.py final
```

Play `out/draft.mp4` or `out/final.mp4`. Append each scene function once.
For your own edit, adapt [strike.rb](examples/strike.rb). Use a fresh project
to avoid overwriting any existing storyboard.

## Write a storyboard

```ruby
require "blood_motion"

story = BloodMotion::Story.new
story.shot(:ruby_strike, seconds: 2, line: "Cut in Blood.", sound: :pop)
File.write("story.json", story.json)
File.write("captions.vtt", story.webvtt)
```

`Story.parse(File.read("story.json"))` imports an existing storyboard.
The CLI accepts `--check story.json` to validate the structure and
`--vtt story.json` to print WebVTT. Validation checks the fields, duration,
transition, sound, scene identifier and WAV path syntax. The renderer checks
whether the scene functions and local files actually exist.

A shot lasts 1 to 600 seconds, rounded up to a 30 fps boundary. Its `line`,
`join`, `sound` and relative `wav` path are optional. See the starter's
[production guide](https://github.com/alexanderop/blood-motion/blob/main/skills/blood-motion/references/production.md)
for values. A recorded voice can extend a shot, so for WAV storyboards
use the renderer's measured `out/captions.srt`. Ruby caption export covers
the full duration of each unvoiced shot.

## Draw a scene

```ruby
s = BloodMotion::Scene.new(:strike, background: "#160309")
y = s.tween(-100, 600, at: 0.1, to: 0.7, ease: :back)
s.circle(800, y, 130, fill: "#ed1036")
puts s.to_blood
```

Draw in a 1600 × 900 viewBox with `circle`, `rect`, `line` and `path`.
`group(x:, y:, rotate:, scale:, opacity:)` nests transforms. Pass a tween
to any numeric attribute. Its normalized window uses Blood's `motion.ease_at`
with `:linear`, `:smooth`, `:cubic`, `:snap`, `:settle` or `:back` easing.

## Share an edit with Bloodshot

Install the optional `bloodshot` gem. The block receives timing and a
Bloodshot layer for each shot. Draw the layers or attach your rendered
footage explicitly. The two renderers have separate sets of visual effects.

```ruby
require "blood_motion"
require "bloodshot"

story = BloodMotion::Story.parse(File.read("story.json"))
film = Bloodshot::Film.new("strike")
story.compose(film) do |entry, layer|
  layer.video("target/plate.mp4", offset: entry.start_ms)
  layer.text(entry.line, x: 48, y: 350, size: 64) if entry.line
end
puts film.to_blood
```

See [Bloodshot for Ruby](https://github.com/Spaceghost/blood-ruby/tree/main/gem)
for the native rendering steps.
