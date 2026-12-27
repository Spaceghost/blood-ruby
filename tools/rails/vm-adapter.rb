# frozen_string_literal: true

# Print the same observations on stock CRuby, CRuby with the adapter, and
# Blood Ruby with fresh source gems. No Rails application or database.
gem "activesupport", "7.2.4" if RUBY_ENGINE == "ruby" && !defined?(Bundler)
require "cgi"
require "erb"
# I18n's map defaults write through the same map. The synchronized
# concurrent-ruby fallback needs a non-locking default callback on this VM.
require "blood_ruby/concurrent_map" if RUBY_ENGINE == "blood-ruby"
require "active_support/inflector"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/object/to_query"
require "active_support/core_ext/string/inflections"
require "active_support/core_ext/string/filters"
require "active_support/core_ext/string/strip"
require "active_support/core_ext/string/indent"
require "active_support/core_ext/object/blank"
require "active_support/multibyte/unicode"
require "active_support/core_ext/erb/util"
require "active_support/core_ext/string/output_safety"

def record(key, value)
  puts [key, value.class.name, value.to_s.b.unpack1("H*")].join("|")
end

def observe
  inflector = ActiveSupport::Inflector
  record :pluralize, inflector.pluralize("person")
  record :singularize, inflector.singularize("indices")
  record :dasherize, inflector.dasherize("issue_notes")
  record :underscore, inflector.underscore("Admin::IssueQuery")
  record :camelize, inflector.camelize("api_client")
  record :humanize, inflector.humanize("author_id")
  record :titleize, inflector.titleize("last_assigned_to")
  record :parameterize, inflector.parameterize("Patch #142 / Reopen")
  record :composing, inflector.transliterate("Cafe\u0301 déjà vu")
  record :decomposed, "A\u030Angstro\u0308m · Café".parameterize
  record :locale_letters, "Øresund Straße".parameterize(separator: "_", preserve_case: true)
  record :message, I18n.interpolate("Issue #%{id} updated by %{author} (%{done}%%)", { id: 42, author: "André", done: 80 })
  record :repeated, I18n.interpolate("%{subject} / %{subject} %{flag} %{status}", { subject: "café 雪", flag: false, status: nil })
  record :formatted, I18n.interpolate("#%<id>05d", { id: 74 })
  record :accents, inflector.transliterate("Cafe\u0301 déjà vu · 東京")
  record :mixed_slug, "München — Æsir & Weiß".parameterize
  record :combining, inflector.transliterate("A\u030A\u0301 и\u0306")
  record :fallback, inflector.transliterate("é語한", "!!")
  record :gb, inflector.transliterate("Crème 語".encode("GB18030")).encode("UTF-8")
  record :hangul, "\u1100\u1161\u11A8".unicode_normalize
  unicode = ActiveSupport::Multibyte::Unicode
  ascii = "Issue 42".dup
  raise "ASCII copy" unless unicode.tidy_bytes(ascii).equal?(ascii)
  record :tidy_bytes, unicode.tidy_bytes("★ \x93patch\x94 and \x80")
  record :tidy_force, unicode.tidy_bytes("é\x81", true)
  record :tidy_valid, unicode.tidy_bytes("é".freeze)
  record :blank?, "　\t ".blank?
  record :squish, "  alpha\n　 beta \t ".squish
  text = "  alpha   beta ".dup
  raise "squish! changed receiver" unless text.squish!.equal?(text)
  record :squish!, text
  record :present?, "　\t".present?
  record :presence, "Issue 42".presence
  record :indent, "x\n\n\té\n z\n".indent(2)
  text = "ok\n\n\r\n".dup
  raise "indent! changed receiver" unless text.indent!(1, ">", true).equal?(text)
  record :indent!, text
  record :empty_lines, "\n\n".dup.indent!(1)
  record :strip_heredoc, "\t\talpha\r\n\t beta\n".strip_heredoc
  record :truncate, "Übermensch".truncate(6)
  record :truncate_literal, "élève: animée".truncate(7, separator: ": ", omission: "…!")
  record :truncate_empty, "Àéßx".truncate(3, omission: "")
  record :truncate_unicode, "a•b•c•d".truncate(5, separator: "•", omission: "!")
  record :truncate_words, "fix the new issue list".truncate_words(3)
  record :truncate_bytes, "café 🐈".truncate_bytes(8)
  record :truncate_words_mark, "fix the new issue list".truncate_words(3, omission: "…")
  record :truncate_words_literal, "one::two::three".truncate_words(2, separator: "::", omission: " »")
  record :truncate_words_unicode, "a••b•c".truncate_words(2, separator: "•", omission: "!")
  record :truncate_bytes_mark, "ok👩🏽‍💻hello".truncate_bytes(12, omission: "[]")
  record :truncate_bytes_no_mark, "a\r\nline".truncate_bytes(2, omission: nil)
  record :emoji, "ok👩🏽‍💻hello".truncate_bytes(12)
  record :han, "日x語言".truncate_bytes(5)
  record :remove, "new_issue.rb".remove("_")
  text = "redmine.redmine".dup
  raise "remove! changed receiver" unless text.remove!("red").equal?(text)
  record :remove!, text
  record :xml_name_escape, ERB::Util.xml_name_escape("field_4")
  record :xml_unicode, ERB::Util.xml_name_escape("3 champ×élément ☂")
  record :xml_symbol, ERB::Util.xml_name_escape(:"雪 1")
  record :json_escape, ERB::Util.json_escape("A&B<z>\u2028")
  safe = ERB::Util.html_escape_once('a<&amp;>"')
  raise "HTML lost safe state" unless safe.html_safe?
  record :html_escape_once, safe
  leaf = +"keep"
  source = { id: 7, "id" => 9, rows: [{ "label" => leaf }, { :"雪" => true }] }.freeze
  strings = source.deep_stringify_keys
  symbols = source.deep_symbolize_keys
  raise "lost nested value" unless strings["rows"][0]["label"].equal?(leaf) && symbols[:rows][0][:label].equal?(leaf)
  raise "changed source" unless source.size == 3 && !source[:rows].equal?(strings["rows"])
  flat = source.stringify_keys
  raise "shared shallow value lost" unless flat["rows"].equal?(source[:rows])
  record :shallow_string, flat["id"]
  record :shallow_symbol, source.symbolize_keys[:id]
  duplicate = source.deep_dup
  raise "shared nested copy" if duplicate[:rows].equal?(source[:rows])
  duplicate[:rows][0]["label"] << "!"
  record :duplicated, duplicate[:rows][0]["label"]
  record :untouched, leaf
  record :query, { labels: ["snow + 雪", nil, "queued"], count: 4, empty: [] }.to_query
  record :query_namespace, { tag: "group[]", sort: [{ z: 3, b: nil }] }.to_query("items")
  record :key_collision, strings["id"]
  record :symbol_collision, symbols[:id]
  record :unicode_key, symbols[:rows][1][:"雪"]
  record :preserved_key, strings["rows"][1].keys.first
  record :frozen_key, strings.keys.first.frozen?
end

observe
if ARGV[0] == "adapter"
  require "blood-ruby-activesupport"
  adapter = BloodRuby::ActiveSupport
  raise "missing adapter" unless adapter.enabled?(:pluralize) && adapter.enabled?(:squish)
  adapter.install!(*adapter::METHODS)
  raise "incomplete installation" unless (adapter::METHODS - [:unwrapped_html_escape, :yaml, :tag_options]).size == 31 && adapter::METHODS.all? { |m| adapter.enabled?(m) }
  raise "missing key override" unless Hash.instance_method(:deep_stringify_keys).owner == adapter::FastKeys
  raise "missing shallow override" unless Hash.instance_method(:stringify_keys).owner == adapter::FastHash
  raise "missing transliteration override" unless ActiveSupport::Inflector.method(:transliterate).owner == adapter::FastMethods
  raise "missing transliterator" unless I18n::Backend::Transliterator::HashTransliterator.instance_method(:transliterate).owner == adapter::FastTransliteration
  raise "missing interpolation override" unless I18n.method(:interpolate_hash).owner == adapter::FastInterpolation
  raise "missing query override" unless Object.instance_method(:to_query).owner == adapter::FastQuery
  raise "missing Unicode override" unless ActiveSupport::Multibyte::Unicode.method(:tidy_bytes).owner == adapter::FastUnicode
  raise "missing string override" unless "".method(:squish).owner == adapter::FastStrings
  raise "missing naming override" unless ActiveSupport::Inflector.method(:pluralize).owner == adapter::FastMethods
  raise "missing escaping override" unless ERB::Util.method(:html_escape_once).owner == adapter::FastXML
end
observe
ActiveSupport::Inflector.inflections(:en) do |rules|
  rules.acronym("API")
  rules.uncountable("widget")
end
record :custom_acronym, ActiveSupport::Inflector.camelize("api_client")
record :custom_uncountable, ActiveSupport::Inflector.pluralize("widget")
record :cgi, CGI.unescape("a+b%2B%20%26")
record :escape, CGI.escape("é 📎")
record :template, ERB.new("Issue <%= 3 * 7 %>").result
if ARGV[0] == "adapter"
  adapter.disable!
  raise "adapter still active" if adapter.enabled?(:pluralize) || adapter.enabled?(:squish)
end
observe
