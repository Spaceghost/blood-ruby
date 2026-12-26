#!/usr/bin/env ruby
# frozen_string_literal: true

# Explicit release command. Obtain versions and artifacts from upstream and
# the registries. Never execute code from a release body or a remote gemspec.
require "digest"
require "fileutils"
require "json"
require "net/http"
require "open3"
require "rubygems"
require "rubygems/package"
require "tmpdir"
require "time"

Dir.chdir(File.expand_path("..", __dir__))

REPO = "Spaceghost/blood-ruby"
ENGINE = "anomalyco/bloodshot"
REGISTRY = "https://rubygems.org"
PIN = "gem/lib/bloodshot/version.rb"
PAGE = "site/public/index.html"
GEM_NAME = "bloodshot"

def output(*args)
  result, status = Open3.capture2(*args)
  abort "#{args[0]} failed (#{status.exitstatus})" unless status.success?
  result.strip
end

def run(*args)
  system(*args, exception: true)
end

def github(path)
  JSON.parse(output("gh", "api", "repos/#{path}"))
end

def installed_digest(version)
  # A cached 404 can survive the first successful push of a new gem.
  uri = URI("#{REGISTRY}/api/v1/versions/#{GEM_NAME}.json?verify=#{Time.now.to_i}")
  res = Net::HTTP.get_response(uri)
  return if res.code == "404"
  res.value
  item = JSON.parse(res.body).find { |r| r["number"] == version && r["platform"] == "ruby" }
  item&.fetch("sha")
end

def github_digest(tag, filename)
  releases = JSON.parse(output("gh", "release", "list", "--repo", REPO, "--limit", "1000", "--json", "tagName"))
  return unless releases.any? { |r| r["tagName"] == tag }
  Dir.mktmpdir do |dir|
    run("gh", "release", "download", tag, "--repo", REPO, "--pattern", filename, "--dir", dir)
    return Digest::SHA256.file(File.join(dir, filename)).hexdigest
  end
end

def match_digest!(where, existing, expected)
  return unless existing
  abort "Different artifact already exists on #{where}. Nothing will be overwritten." unless existing == expected
  puts "#{where} checksum verified"
end

def pin_source(version, sha, epoch)
  <<~RUBY
    # frozen_string_literal: true

    module Bloodshot
      VERSION = "#{version}"
      ENGINE_REVISION = "#{sha}"
      SOURCE_EPOCH = #{epoch}
    end
  RUBY
end

def write_pin(pin, version)
  File.write(PIN, pin)
  html = File.read(PAGE)
  html.sub!(%r{bloodshot <span> / \d+\.\d+\.\d+}, "bloodshot <span> / #{version}")
  html.gsub!(%r{/bloodshot-\d+\.\d+\.\d+\.gem}, "/bloodshot-#{version}.gem")
  File.write(PAGE, html)
end

def release_notes(version, rev)
  <<~TEXT
    Compose motion graphics in Ruby for [Bloodshot v#{version}](https://github.com/#{ENGINE}/tree/#{rev}). This independent Ruby adapter emits Blood source. Install the matching engine separately to render it.

    ```sh
    gem install --local bloodshot-#{version}.gem
    bloodshot-rb --demo > contact.blood
    ```

    [Example, installation and rendering guide](https://github.com/#{REPO}/tree/bloodshot-v#{version}/gem)
  TEXT
end

mode = ARGV.shift || "--status"
abort "usage: release-gem.rb [--status|--prepare|--publish|--github-only]" unless
  %w[--status --prepare --publish --github-only].include?(mode) && ARGV.empty?

upstream = github("#{ENGINE}/releases/latest")
tag = upstream.fetch("tag_name")
abort "Unexpected engine release" unless /\Av\d+\.\d+\.\d+\z/.match?(tag) && !upstream["prerelease"] && !upstream["draft"]
version = tag.delete_prefix("v")
commit = github("#{ENGINE}/commits/#{tag}")
rev = commit.fetch("sha")
abort "Unexpected engine revision" unless /\A[0-9a-f]{40}\z/.match?(rev)
epoch = Time.iso8601(commit.fetch("commit").fetch("committer").fetch("date")).to_i
desired = pin_source(version, rev, epoch)
pin = File.read(PIN)
current = pin[/VERSION = "([^"]+)"/, 1]
abort "Refusing an engine downgrade" if Gem::Version.new(current) > Gem::Version.new(version)
abort "The existing upstream tag changed. Inspect it before releasing." if current == version && pin != desired
release = "bloodshot-#{tag}"
file = "bloodshot-#{version}.gem"
puts "Bloodshot #{tag}, #{rev}. Local gem #{current}."

if mode == "--prepare"
  write_pin(desired, version)
  exit
end
remote = installed_digest(version)
github = github_digest(release, file)
if mode == "--status"
  puts "GitHub #{github || 'unpublished'}", "RubyGems.org #{remote || 'unpublished'}"
  exit
end

if remote && github && remote == github && pin == desired
  puts "Already released. GitHub and RubyGems.org agree on #{remote}."
  exit
end

abort "Use a clean main checkout for publishing" unless
  output("git", "branch", "--show-current") == "main" &&
  output("git", "status", "--porcelain", "--", "gem", PAGE).empty?
abort "Uncommitted changes to the release inputs" unless output("git", "diff", "--name-only", "HEAD", "--",
  "tools/release", "tools/release-gem.rb", "tools/build-gem.sh", "tools/test-gem.sh", "tools/gem-matrix.sh").empty?
abort "Run gem signin once to save a RubyGems.org key" if
  mode == "--publish" && !remote && ENV["GEM_HOST_API_KEY"].to_s.empty? && Gem.configuration.rubygems_api_key.to_s.empty?

write_pin(desired, version) unless pin == desired
run("make", "build")
run("./tools/test-gem.sh")
run("./tools/gem-matrix.sh")
path = File.join("pkg", file)
package = Gem::Package.new(path)
package.verify
abort "Mismatched gem name, version or engine" unless
  package.spec.name == GEM_NAME && package.spec.version.to_s == version && package.spec.metadata["bloodshot_revision"] == rev
sha = Digest::SHA256.file(path).hexdigest
puts "#{sha}  #{file}"
match_digest!("GitHub", github, sha)
match_digest!("RubyGems.org", remote, sha)

if pin != desired
  run("git", "add", "--", PIN, PAGE)
  run("git", "commit", "--only", "-m", "Match Bloodshot #{tag}", "--", PIN, PAGE)
end
head = output("git", "rev-parse", "HEAD")
run("git", "push", "origin", "HEAD:main") unless output("git", "ls-remote", "origin", "refs/heads/main").split.first == head
unless github
  Dir.mktmpdir do |dir|
    notes = File.join(dir, "notes.md")
    sums = File.join(dir, "SHA256SUMS")
    File.write(notes, release_notes(version, rev))
    File.write(sums, "#{sha}  #{file}\n")
    run("gh", "release", "create", release, "--repo", REPO, "--target", head,
        "--title", "Bloodshot for Ruby #{version}", "--notes-file", notes, path, sums)
  end
  match_digest!("GitHub", github_digest(release, file) || "missing", sha)
end
exit if mode == "--github-only" || remote

run(Gem.ruby, "-S", "gem", "push", path, "--host", REGISTRY)
12.times do |attempt|
  digest = installed_digest(version)
  if digest
    match_digest!("RubyGems.org", digest, sha)
    exit
  end
  sleep 5 if attempt < 11
end
abort "Push completed but the registry has not indexed the new version yet. Run ./tools/release to check both registries."
