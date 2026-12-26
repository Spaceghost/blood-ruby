# Bloodshot for Ruby

A small, independent RubyGem for composing [Bloodshot](https://github.com/anomalyco/bloodshot) scenes. It compiles a Ruby timeline to a standalone Blood program. Rendering uses the upstream engine, which is installed separately.

## Install

Use the [blood-ruby gem source](https://spacegho.st/blood-ruby#film) or install a [release asset](https://github.com/Spaceghost/blood-ruby/releases) using `gem install --local <file.gem>`. A dedicated gem home makes the same installation visible to both interpreters.

```sh
export GEM_HOME="$PWD/.gems"
gem install --clear-sources --source https://spacegho.st/blood-ruby/ bloodshot --no-document
"$GEM_HOME/bin/bloodshot-rb" --demo > contact.blood
```

To write your own scene, save this as `contact.rb`, or start with [the two-shot example](https://github.com/Spaceghost/blood-ruby/blob/main/gem/examples/contact.rb).

```ruby
require "bloodshot"

film = Bloodshot::Film.new("contact", samples: 4)
film.font(:poster, "assets/fonts/anton.ttf")
film.shot("Strike", 2000) do |s|
  y = s.tween(172, 120, over: 500, ease: :glide)
  s.text("RUBY", face: :poster, size: 194, x: 54, y: y, color: "#dc1f3a")
end

puts film.to_blood
```

The installed `bloodshot-rb` command can run a trusted script with optional arguments. You can also use either interpreter directly.

```sh
ruby contact.rb > contact.blood
blood-ruby contact.rb > other.blood
cmp contact.blood other.blood
```

Check out the [Bloodshot release](https://github.com/anomalyco/bloodshot/releases) that matches `bloodshot-rb --version`. The tested engine commit is available as `Bloodshot::ENGINE_REVISION`. Run `./scripts/bloodshot setup` and place the generated program at `src/examples/flagship/contact.blood`. The name passed to `Film.new` must match the filename. Then run these commands in that checkout.

```sh
./scripts/bloodshot verify contact
./scripts/bloodshot frame contact f56 target/contact.png
./scripts/bloodshot render contact target/contact.mp4
```

## Drawing

Each shot starts at local time zero, with a hard cut and a named beat. Durations, offsets and tween windows are integer milliseconds. Use a 960 × 540 stage with a top-left origin for 1920 × 1080 at 60 fps. A film can take a `title:`, a WAV path in `audio:` and `samples:` for the shutter. All file paths refer to the renderer's working directory.

| Shot method | Parameters |
| --- | --- |
| `text(value, x:, y:, size:)` | Single line, optional `face:`, `tracking:` in em, `color:` |
| `rect(x:, y:, w:, h:, color:)` | Optional `radius:` |
| `polygon(points, color:)` | Array of three or more `[x, y]` vertices of a convex polygon |
| `image(path)` | Still, optional `x:`, `y:`, `w:`, `h:` |
| `video(path)` | Same bounds as an image, optional `offset:` into source |
| `tween(from, to, at: 0, over: duration, ease: :glide)` | Use for positions, dimensions and opacity. Curves include `:linear`, `:glide`, `:snap`, `:whip`, `:exit`, `:in`, `:out` and `:overshoot` |

Colors use `#rrggbb`. Each drawing command takes optional `opacity:` between 0 and 1. The renderer places panels behind images and type. Register up to 240 font files using `film.font(:name, path)`. Use trusted scripts and local assets. The gem never invokes a shell, downloads assets or starts a render.

Developed as part of [blood-ruby](https://github.com/Spaceghost/blood-ruby). The upstream Bloodshot engine and its authors are independent of this gem.
