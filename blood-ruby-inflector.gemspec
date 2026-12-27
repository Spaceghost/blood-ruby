# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = "blood-ruby-inflector"
  s.version = "0.13.0.dev"
  s.summary = "In-process blood-ruby naming and string operations for CRuby, JRuby and TruffleRuby"
  s.description = "Share blood-ruby's naming and text kernels with CRuby, JRuby and TruffleRuby. The source gem builds a private Blood static library and a small Ruby extension."
  s.authors = ["Spaceghost"]
  s.homepage = "https://spacegho.st/blood-ruby"
  s.metadata["source_code_uri"] = "https://github.com/Spaceghost/blood-ruby"
  s.required_ruby_version = ">= 3.1"
  s.files = %w[
    lib/blood_ruby/inflector.rb lib/blood_ruby/inflector_ffi.rb lib/blood_ruby/inflector_methods.rb
    src/inflector.blood src/text_filters.blood src/english.blood
    src/transliteration.blood src/latin_nfc_table.blood src/interpolation.blood
    ext/blood_ruby_inflector/build.rb ext/blood_ruby_inflector/exports.blood.in
    ext/blood_ruby_inflector/extconf.rb ext/blood_ruby_inflector/inflector_native.c
    notices/ActiveSupport-MIT-LICENSE notices/Blood-LICENSE notices/Blood-THIRD-PARTY-NOTICES.md notices/Blood-UNICODE-LICENSE.txt
  ]
  s.extensions = ["ext/blood_ruby_inflector/extconf.rb"]
  s.require_paths = ["lib"]
end
