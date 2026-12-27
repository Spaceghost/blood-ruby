# frozen_string_literal: true

require "fileutils"
require "tmpdir"

module BloodInflectorBuild
  def self.compile(destination, shared: nil)
    root = File.expand_path("../..", __dir__)
    destination = File.expand_path(destination)
    FileUtils.mkdir_p(destination)
    Dir.mktmpdir("blood-inflector-") do |tmp|
      dir = "#{tmp}/source"
      FileUtils.mkdir_p("#{dir}/src")
      %w[inflector text_filters english transliteration latin_nfc_table interpolation].each { |name| FileUtils.cp("#{root}/src/#{name}.blood", "#{dir}/src/") }
      FileUtils.cp("#{__dir__}/exports.blood.in", "#{dir}/src/exports.blood")
      File.write("#{dir}/package.blood", <<~BLOOD)
        Package {
            name: "blood_ruby"
            entry: "blood_ruby.main"
            ffi: Ffi { symbols: ["bru_literal_attribute", "bru_interpolate", "bru_interpolation_spans", "bru_nfc", "bru_non_ascii", "bru_approximate", "bru_query_pair", "bru_dasherize", "bru_html_escape_once", "bru_html_unchanged", "bru_tidy_bytes", "bru_indent", "bru_remove", "bru_truncate", "bru_inflect_number", "bru_underscore", "bru_camelize", "bru_blank", "bru_xml_name", "bru_xml_escape", "bru_squish", "bru_strip_heredoc", "bru_parameterize", "bru_humanize", "bru_titleize", "bru_truncate_words", "bru_truncate_bytes", "bru_character_prefix", "bru_word_prefix", "bru_byte_prefix", "bru_json_escape"] }
        }
      BLOOD
      # Give the isolated build its own workspace and a private runtime prefix.
      env = { "BLOOD_DB" => "#{tmp}/store", "BLOOD_CPU" => ENV.fetch("BLOOD_CPU", "generic") }
      system(env, ENV.fetch("BLOOD", "blood"), "build", "--release", "--emit", shared ? "cdylib" : "staticlib",
             "--rt-prefix", "bru", "--emit-header", "bru.h", "-o", shared || "libbru.a",
             chdir: dir, exception: true)
      files = shared ? [shared] : %w[bru.h libbru.a]
      files.each { |name| FileUtils.cp("#{dir}/#{name}", destination) }
    end
  end
end

BloodInflectorBuild.compile(ARGV.fetch(0)) if __FILE__ == $PROGRAM_NAME
