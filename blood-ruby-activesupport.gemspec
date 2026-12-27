# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = "blood-ruby-activesupport"
  s.version = "0.13.0.dev"
  s.summary = "Opt individual ActiveSupport transformations into blood-ruby"
  s.description = "Accelerate selected ActiveSupport naming, text, query and hash operations. Keep Rails in charge of unsupported types, custom rules and disabled methods."
  s.authors = ["Spaceghost"]
  s.homepage = "https://spacegho.st/blood-ruby"
  s.metadata["source_code_uri"] = "https://github.com/Spaceghost/blood-ruby"
  s.required_ruby_version = ">= 3.1"
  s.files = %w[lib/blood-ruby-activesupport.rb lib/blood_ruby/active_support.rb]
  s.require_paths = ["lib"]
  s.add_runtime_dependency "activesupport", ">= 7.2", "< 8.2"
  s.add_runtime_dependency "blood-ruby-inflector", "~> 0.13.0.dev"
end
