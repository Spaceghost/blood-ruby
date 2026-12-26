# blood-ruby / the announcement

[Watch the film](https://spacegho.st/blood-ruby#film) ·
[Play the current benchmarks](https://spacegho.st/blood-ruby/live.html) ·
[Download the release](https://github.com/Spaceghost/blood-ruby/releases/tag/blood-ruby-film-v0.2.0)

The 40-second edit is a snapshot of [v0.2.0 measurements](https://github.com/Spaceghost/blood-ruby/tree/v0.2.0/results).
Check out the `blood-ruby-film-v0.2.0` tag to reproduce that edit. Building from
main uses the measurements in the current working tree. The interactive film
follows new samples with `python3 tools/live.py --runs 7`.

## Make the edit

Build `bin/blood-ruby` and put CRuby, RubyGems and Python 3 on PATH. From the
repository root, run `film/build.sh scenes`. It installs the two local gems
in independent temporary homes, runs both programs under both interpreters
and rejects any byte difference in the five outputs. This step needs no GPU,
media tools or other repositories.

* [registers.rb](registers.rb) uses blood-motion to animate the iris, three
  registers and paths delivering the operands to the lens.
* [announce.rb](announce.rb) reads the JSON reports, verifies the interpreter
  digest across all four inputs, computes per-run medians and sets the titles,
  bar lengths and captions. A Blood Motion storyboard controls the cuts in
  Bloodshot. [typeset.blood.in](typeset.blood.in) accommodates the Linux
  host's font estimates. An extra layer puts the chart ink above the video.
* The ruby in [plate.mjs](plate.mjs) shares the website's cutting planes
  and ray tracer. [liquid.glsl](liquid.glsl) adds an orbiting ribbon to the
  drops. The camera samples an aperture and shutter eight times per frame.
  [print.frag](print.frag) adds grain, halation and a moving exposure mask.
* [contact.flac](contact.flac) is the original instrumental score generated
  for this film with OpenAI Sound. [mix.ffgraph](mix.ffgraph) adds air
  and low-frequency movement to the camera changes. The native iris plate
  contributes picture only.

| Time | On screen |
| --- | --- |
| 00–08 s | The drop, the ruby and the interpreter |
| 08–12 s | `puts 6 * 7` through the register VM |
| 12–20 s | Fresh startup and a ten-run Fibonacci batch on four VMs |
| 20–28 s | Opt-in ActiveSupport methods and the Redmine call replay |
| 28–32 s | Redmine tests and the six-page comparison on CRuby |
| 32–40 s | Selected CRuby bootstrap cases and the playground |

The method timings come from replaying actual Redmine calls. In this release
the six-page median with the adapter was slower. The full Rails application
ran under CRuby. The bootstrap count only covers the selected assertions.

## Render on Linux x86-64

Use Blood 0.0.23, Node 26.10 with `--experimental-ffi`, an EGL/GLES 3
implementation, Python 3, FFmpeg with libx264, a C compiler, and the
[Bloodshot Linux dependencies](https://github.com/anomalyco/bloodshot/blob/v0.1.1/docs/setup.md).
The film workspaces must live outside this interpreter's source tree.
Use separate disposable clones because the build adds a generated example
and overwrites the named plates in Bloodshot's `target/` directory.

```sh
export BLOOD_MOTION="$HOME/.cache/blood-ruby/blood-motion"
export BLOODSHOT="$HOME/.cache/blood-ruby/bloodshot-v0.1.1"
git clone https://github.com/Spaceghost/blood-motion.git "$BLOOD_MOTION"
git -C "$BLOOD_MOTION" checkout --detach a240b75dfe06d38e89752aabc77ebbd3565b51e5
git clone --branch v0.1.1 https://github.com/anomalyco/bloodshot.git "$BLOODSHOT"
(cd "$BLOODSHOT" && ./scripts/bloodshot setup)
film/build.sh
```

All film products stay in the ignored `film/out/`. Allow at least 10 GiB
for the intermediates. Results depend on GPU, render drivers and encoder.
For the original offline plate use `ENCODER=nvenc` on NVIDIA. The default
is libx264. Set `DEVICE` to an EGL device number or `-1` for surfaceless Mesa.
The optional [Containerfile](Containerfile) supplies the native Bloodshot
dependencies and WGPU. [clang](clang) is a wrapper for Clang 23's deprecated
vector builtins in Bloodshot 0.1.1.

For staged work, run `film/build.sh registers` and `film/plates.sh` once.
Then run `film/build.sh render` after changing the edit. It checks all
2,400 frames and the stereo mix, and exports a lossless RGB + PCM master.
`film/encode.sh` makes two H.264/AAC editions from the master, checks
stream properties and decodes both in full. The smaller edition fits the
Cloudflare asset limit. The WebVTT track is in `film/out/announcement.vtt`.
