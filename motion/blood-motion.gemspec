# frozen_string_literal: true

require_relative "lib/blood_motion/version"

Gem::Specification.new do |s|
  s.name = "blood-motion"
  s.version = BloodMotion::VERSION
  s.authors = ["Spaceghost"]
  s.summary = "Author Blood Motion storyboards and animated SVG scenes in Ruby"
  s.description = "An independent Ruby toolkit for Blood Motion. Compile native Blood scene functions, validate shot timing and export captions. Share an edit with Bloodshot on CRuby and blood-ruby."
  s.homepage = "https://spacegho.st/blood-ruby#film"
  s.metadata["source_code_uri"] = "https://github.com/Spaceghost/blood-ruby/tree/main/motion"
  s.metadata["documentation_uri"] = "https://github.com/Spaceghost/blood-ruby/blob/blood-motion-v#{s.version}/motion/README.md"
  s.metadata["blood_motion_revision"] = BloodMotion::STARTER_REVISION
  s.files = Dir["lib/**/*.rb", "examples/*.rb", "exe/*", "README.md"]
  s.bindir = "exe"
  s.executables = ["blood-motion-rb"]
  s.require_paths = ["lib"]
  s.required_ruby_version = ">= 3.1"
end
