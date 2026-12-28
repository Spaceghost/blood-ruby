# Releasing Bloodshot for Ruby

Use a clean checkout of `main` with the pinned CRuby from `make runtimes`, Blood,
Podman, and GitHub CLI access to Spaceghost/blood-ruby. Authenticate with
`gem signin` or supply a RubyGems.org push key through its standard environment.
Keep credentials outside the repository.

```sh
./tools/release             # Compare the latest stable engine with both registries
./tools/release --publish   # Run one release
```

Each invocation looks up the latest stable `anomalyco/bloodshot` release. A tag
like `v0.1.1` maps to `bloodshot` version `0.1.1` and GitHub release
`bloodshot-v0.1.1`. The binary gem records the engine commit. Pre-releases,
toolchain tags, downgrades and moved versions are excluded. No AI service is used.

The release command updates the pin and site link, builds the gem with the
upstream commit timestamp, installs it in an isolated home, compares generated
Blood source under blood-ruby and CRuby, and runs the CRuby container matrix.
It commits any version bump, pushes main, creates a GitHub release with a
checksum file, then uses RubyGems to push the same bytes. It checks both
registries before publishing and refuses to replace a different artifact.
Rerun the command to resume an interrupted release. Nothing runs in the background.

For manual review, `./tools/release --prepare` updates only the pin and site
link. Run `./tools/test-gem.sh` after `make build` and copy
`pkg/test/contact.blood.txt` to `src/examples/flagship/contact.blood` in the
recorded upstream checkout. Run `./scripts/bloodshot verify contact` there
and review the rendered example. Commit reviewed changes before publishing.

The Cloudflare index is a separate mirror. `site/build-gem.sh` adds the
current gem and regenerates both indexes. Use a full checkout and the
[site guide](https://github.com/Spaceghost/blood-ruby/tree/main/site)
for deployment and testing.
