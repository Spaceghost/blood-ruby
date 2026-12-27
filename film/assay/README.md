# Five calls, three Rubies

[Watch the 16-second film](https://spacegho.st/blood-ruby/activesupport) ·
[Interactive comparison](https://spacegho.st/blood-ruby#activesupport) ·
[Release files](https://github.com/Spaceghost/blood-ruby/releases/tag/activesupport-film-v0.11.0)

The poster and the first shot share a Bloodshot scene. Its figures measure
the `issue_card` string workload on CRuby, JRuby and TruffleRuby. Each run
compares stock ActiveSupport against the adapter on the same engine. See the
[0.11.0 samples](https://github.com/Spaceghost/blood-ruby/blob/v0.11.0/results/components.md)
for per-process timings and tradeoffs. The standalone VM and full Rails
requests have separate benchmarks.

## Make an edition

From the repo root with CRuby and a freshly built `bin/blood-ruby`, run
`film/assay/render.sh scenes`. It installs the two local gems in isolated
homes and checks all five outputs for byte equality. The Ruby program reads
`results/components.json`, checks the release, workload inputs, output hashes
and arithmetic, and calculates bar lengths and captions. Use the film release
tag to reproduce this edition. A new release uses the current measurements.
Recheck title fit before shipping if the number of digits changes.

Full rendering needs the [Linux film tooling](../README.md), a disposable
Bloodshot v0.1.1 checkout with its own pinned toolchain and dependencies, and
Blood 0.0.24 on PATH for the native motion layer. Point `BLOODSHOT` at that
checkout. Set `BLOOD_MOTION` to a checkout of
[the 0.0.24 update](https://github.com/Spaceghost/blood-motion/tree/d1733ce9c5f704de9833384f6edca16c0837ef59).
Allow 6 GiB for intermediates. Run `film/assay/render.sh all` or use the
individual stages.

* `motion` builds a fresh Blood Motion project and renders the animated dial,
  cut ruby mark, registration crosses and timing strip. Its starter music is
  removed. Only the image stream enters the composite.
* `plates` traces the website's ruby, liquid sheet and falling droplets at
  eleven shutter samples per frame. It screens the vector marks onto the
  exposed image. Set `DEVICE=-1` for surfaceless Mesa.
* `film` composes the timed type, rules, data and score in Bloodshot. It
  renders the poster at frame 0 and chart at frame 609 with the same shutter
  as the master. A deterministic print pass adds paper texture, moving grain
  and flecks. The original instrumental score in `carmine.flac` was created
  for this cut with OpenAI Sound.

The final files in `film/out/assay` include JPG, PNG, H.264/AAC and WebVTT.
The encoder verifies both streams and decodes all 960 frames. Graphics drivers
and encoders can change the final bytes. The website checks the published
edition against `site/assay.sha256` and keeps its figures pinned.
