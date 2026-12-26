# frozen_string_literal: true

require_relative "lib/bloodshot/version"

Gem::Specification.new do |s|
  s.name = "bloodshot"
  s.version = Bloodshot::VERSION
  s.authors = ["Spaceghost"]
  s.summary = "Compose motion graphics in Ruby for the Bloodshot renderer"
  s.description = "A standalone Ruby scene compiler for Bloodshot. Write timed shots, animated typography, geometry and video layers in Ruby and emit a native Blood program."
  s.homepage = "https://spacegho.st/blood-ruby#film"
  s.metadata["source_code_uri"] = "https://github.com/Spaceghost/blood-ruby/tree/main/gem"
  s.metadata["bloodshot_revision"] = Bloodshot::ENGINE_REVISION
  s.metadata["documentation_uri"] = "https://github.com/Spaceghost/blood-ruby/blob/bloodshot-v#{s.version}/gem/README.md"
  s.files = Dir["lib/**/*.rb", "examples/*.rb", "exe/*", "README.md"]
  s.bindir = "exe"
  s.executables = ["bloodshot-rb"]
  s.require_paths = ["lib"]
  s.required_ruby_version = ">= 3.0"
end
