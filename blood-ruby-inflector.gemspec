# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = "blood-ruby-inflector"
  s.version = "0.2.0"
  s.summary = "The blood-ruby ASCII inflector and text filters as an in-process CRuby extension"
  s.description = "Share blood-ruby's naming and text kernels with CRuby. The source gem builds a private Blood static library and a small Ruby extension."
  s.authors = ["Spaceghost"]
  s.homepage = "https://spacegho.st/blood-ruby"
  s.metadata["source_code_uri"] = "https://github.com/Spaceghost/blood-ruby"
  s.required_ruby_version = ">= 3.1"
  s.files = %w[
    lib/blood_ruby/inflector.rb src/inflector.blood src/text_filters.blood
    ext/blood_ruby_inflector/build.rb ext/blood_ruby_inflector/exports.blood.in
    ext/blood_ruby_inflector/extconf.rb ext/blood_ruby_inflector/inflector_native.c
    notices/Blood-THIRD-PARTY-NOTICES.md
  ]
  s.extensions = ["ext/blood_ruby_inflector/extconf.rb"]
  s.require_paths = ["lib"]
end
