# frozen_string_literal: true

require "active_support/inflector"
require "blood_ruby/inflector"
require "blood_ruby/inflector_methods" if RUBY_ENGINE == "blood-ruby"

module BloodRuby
  module Inflector::XMLMethods
    def html_escape_once(s)
      result = BloodRuby::Inflector.html_escape_once(s)
      result ? result.html_safe : super
    end

    def json_escape(s)
      result = BloodRuby::Inflector.json_escape(s)
      return super unless result
      s.html_safe? ? result.html_safe : result
    end
  end

  # Install during application initialization. Removing a method from the
  # prepended module restores the original owner without a forwarding call.
  module ActiveSupport
    METHODS = %i[pluralize singularize dasherize underscore camelize humanize titleize parameterize
                 blank? squish squish! indent indent! strip_heredoc truncate truncate_words truncate_bytes remove remove!
                 tidy_bytes xml_name_escape json_escape html_escape_once deep_stringify_keys deep_symbolize_keys]
    HASH_METHODS = defined?(Inflector::HashMethods) ? %i[stringify_keys symbolize_keys deep_dup].freeze : [].freeze
    METHODS.concat(HASH_METHODS)
    METHODS << :to_query if defined?(Inflector::QueryMethods)
    # The ERB shipped with CRuby 3.1 copies even untouched ASCII strings.
    METHODS << :unwrapped_html_escape if RUBY_ENGINE == "ruby" && !RUBY_VERSION.start_with?("3.1.")
    # Psych 5.2.2 (shipped with CRuby 3.4) unconditionally searches for
    # stringio on every YAML dump. Other tested releases avoid this lookup.
    if RUBY_ENGINE == "ruby" && (RUBY_VERSION.start_with?("3.4.") || defined?(::Psych::VERSION))
      begin
        require "psych"
        METHODS << :yaml if ::Psych::VERSION == "5.2.2"
      rescue LoadError => error
        raise unless error.path == "psych"
      end
    end
    METHODS.freeze
    # Very short calls can cost more over FFI than Ruby's own matchers.
    # Keep them available for explicit selection and backend comparisons.
    DEFAULTS = case RUBY_ENGINE
               when "ruby" then METHODS
               when "blood-ruby"
                 (METHODS - %i[xml_name_escape json_escape html_escape_once]).freeze
               when "truffleruby"
                 # On short model names the FFI call costs more than Rails' camelize.
                 %i[pluralize singularize underscore humanize titleize
                    squish squish! indent indent! strip_heredoc truncate_words truncate_bytes
                    tidy_bytes xml_name_escape].freeze
               else
                 %i[pluralize singularize underscore camelize humanize titleize parameterize
                    blank? squish squish! indent indent! strip_heredoc truncate_words truncate_bytes
                    tidy_bytes xml_name_escape].freeze
               end
    module FastMethods; end
    module FastStrings; end
    module FastXML; end
    module FastUnicode; end
    module FastStream; end
    module FastKeys; end
    module FastHash; end
    module FastArray; end
    module FastQuery; end

    module KeyMethods
      def deep_stringify_keys
        BloodRuby::Inflector.deep_keys(self, false) || super
      end

      def deep_symbolize_keys
        BloodRuby::Inflector.deep_keys(self, true) || super
      end
    end

    # Only change the final stream write, after Psych has built the tree.
    # Class permissions, aliases, tags and custom encoders stay with Psych.
    module StreamWriter
      def yaml(io = nil, options = {})
        return super unless instance_of?(::Psych::Nodes::Stream) && defined?(::StringIO)
        destination = io || ::StringIO.new(+"")
        ::Psych::Visitors::Emitter.new(destination, options).accept(self)
        io || destination.string
      end
    end

    # The order, regexp source and options, and exact replacement bytes
    # of the default English rules agree across Rails 7.2, 8.0 and 8.1.
    # Take a deep snapshot only at installation. Check the live rules on
    # every call, including in-place edits to a replacement string.
    module English
      PLURALS = "e38d07b4004f440d0188383227928d7f9de6027492e5c2d804ae5af26f11e8af"
      SINGULARS = "b0d4811c0ae799c7cea16a6c940945a575e97bf83d14f6f89719a7ee2eef47ee"

      def self.snapshot(rules, fingerprint)
        return unless rules.instance_of?(Array)
        pairs = rules.map do |pair|
          return unless pair.instance_of?(Array) && pair.size == 2
          pattern, replacement = pair
          return unless pattern.instance_of?(Regexp) && replacement.instance_of?(String)
          return unless pattern.source.ascii_only? && replacement.ascii_only? &&
            !pattern.source.match?(/[\0\1]/) && !replacement.match?(/[\0\1]/)
          [pattern, replacement.frozen? ? replacement : replacement.dup.freeze].freeze
        end.freeze
        bytes = pairs.map { |p, s| [p.source, p.options, s].join("\0") }.join("\1")
        pairs if Digest::SHA256.hexdigest(bytes) == fingerprint
      end

      # Rails 7.2 and 8.0 scan a small array of independent regexps on
      # every call. Only bypass that scan if Rails still uses exactly the
      # default patterns, in order, and the original predicate is installed.
      def self.default_uncountables(set)
        return unless RUBY_ENGINE == "ruby" && set.instance_variable_defined?(:@regex_array)
        method = set.method(:uncountable?)
        return unless method.owner == ::ActiveSupport::Inflector::Inflections::Uncountables &&
          method.source_location&.first&.end_with?("/active_support/inflector/inflections.rb")
        patterns = set.instance_variable_get(:@regex_array)
        words = %w[equipment information rice money species series fish sheep jeans police]
        return unless patterns.instance_of?(Array) && patterns == words.map { |word| /\b#{word}\Z/i }
        [method, patterns.dup.freeze].freeze
      end

      def self.prepare
        require "digest/sha2"
        rules = ::ActiveSupport::Inflector.inflections
        @plurals = snapshot(rules.plurals, PLURALS)
        @singulars = snapshot(rules.singulars, SINGULARS)
        @uncountables = default_uncountables(rules.uncountables)
      end

      def self.apply(word, plural)
        return unless String === word && word.instance_of?(String) && word.ascii_only?
        rules = ::ActiveSupport::Inflector.inflections
        live = plural ? rules.plurals : rules.singulars
        saved = plural ? @plurals : @singulars
        return unless saved && Inflector.same_rules?(live, saved)
        return if word.empty?
        set = rules.uncountables
        expected = @uncountables
        if expected && set.method(:uncountable?) == expected.first &&
           expected.last == set.instance_variable_get(:@regex_array)
          return Inflector.inflect_number(word, plural, true)
        end
        return if set.uncountable?(word)
        Inflector.inflect_number(word, plural, false)
      end
    end

    module Naming
      def dasherize(underscored_word)
        BloodRuby::Inflector.dasherize(underscored_word) || super
      end

      def pluralize(word, locale = :en)
        return super unless :en.equal?(locale)
        English.apply(word, true) || super
      end

      def singularize(word, locale = :en)
        return super unless :en.equal?(locale)
        English.apply(word, false) || super
      end

      def underscore(camel_cased_word)
        if BloodRuby::ActiveSupport.default_acronyms?
          result = BloodRuby::Inflector.underscore(camel_cased_word)
          return result unless result.nil?
        end
        super
      end

      def camelize(term, uppercase_first_letter = true)
        if BloodRuby::ActiveSupport.default_acronyms?
          upper = case uppercase_first_letter
                  when true, :upper then true
                  when false, nil, :lower then false
                  else return super
                  end
          result = BloodRuby::Inflector.camelize(term, upper)
          # capitalize may return its receiver for an empty string.
          return result if result && !result.empty?
        end
        super
      end

      def parameterize(string, separator: "-", preserve_case: false, locale: nil)
        result = BloodRuby::Inflector.parameterize(string, separator, preserve_case)
        return result if result
        super
      end

      def humanize(lower_case_and_underscored_word, capitalize: true, keep_id_suffix: false)
        if BloodRuby::ActiveSupport.default_humans?
          result = BloodRuby::Inflector.humanize(lower_case_and_underscored_word, capitalize, keep_id_suffix)
          return result if result
        end
        super
      end

      def titleize(word, keep_id_suffix: false)
        if BloodRuby::ActiveSupport.default_humans?
          result = BloodRuby::Inflector.titleize(word, keep_id_suffix)
          return result if result
        end
        super
      end
    end

    class << self
      def install!(*methods)
        methods = DEFAULTS if methods.empty?
        methods.each do |name|
          raise ArgumentError, "unsupported method #{name.inspect}" unless METHODS.include?(name)
        end
        keys = %i[stringify_keys symbolize_keys deep_stringify_keys deep_symbolize_keys]
        if methods.intersect?(keys)
          require "active_support/core_ext/hash/keys"
          methods = methods - keys if RUBY_ENGINE != "blood-ruby" && !standard_keys?
        end
        if methods.include?(:deep_dup)
          require "active_support/core_ext/object/deep_dup"
          methods = methods - [:deep_dup] if RUBY_ENGINE != "blood-ruby" && !rails_hash?(:deep_dup, "object/deep_dup")
        end
        if methods.include?(:to_query)
          require "active_support/core_ext/object/to_query"
          methods = methods - [:to_query] unless RUBY_ENGINE == "blood-ruby" || standard_query?
        end
        English.prepare if methods.intersect?([:pluralize, :singularize])
        require "active_support/multibyte/unicode" if methods.include?(:tidy_bytes)
        require "active_support/core_ext/object/blank" if methods.intersect?([:blank?, :xml_name_escape])
        require "active_support/core_ext/string/filters" if methods.intersect?(
          [:squish, :squish!, :truncate, :truncate_words, :truncate_bytes, :remove, :remove!]
        )
        require "active_support/core_ext/string/indent" if methods.intersect?([:indent, :indent!])
        require "active_support/core_ext/string/strip" if methods.include?(:strip_heredoc)
        require "active_support/core_ext/erb/util" if methods.intersect?([:xml_name_escape, :unwrapped_html_escape])
        require "active_support/core_ext/string/output_safety" if methods.intersect?([:json_escape, :html_escape_once, :unwrapped_html_escape])
        if methods.include?(:unwrapped_html_escape) && !identity_escape?
          methods = methods - [:unwrapped_html_escape]
        end
        select_methods(::ActiveSupport::Inflector.singleton_class, FastMethods, Naming, methods)
        select_methods(Hash, FastKeys, KeyMethods, methods)
        select_methods(Hash, FastHash, Inflector::HashMethods, methods) unless HASH_METHODS.empty?
        if defined?(Inflector::QueryMethods)
          select_methods(Object, FastQuery, Inflector::QueryMethods, methods)
          select_methods(Array, FastArray, Inflector::ArrayMethods, methods) if defined?(Inflector::ArrayMethods)
        end
        select_methods(String, FastStrings, Inflector::StringMethods, methods)
        select_methods(defined?(::ERB::Util) && ::ERB::Util.singleton_class, FastXML, Inflector::XMLMethods, methods)
        unicode = methods.include?(:tidy_bytes) && ::ActiveSupport::Multibyte::Unicode.singleton_class
        select_methods(unicode, FastUnicode, Inflector::UnicodeMethods, methods)
        stream = methods.include?(:yaml) && ::Psych::Nodes::Stream
        if stream && standard_writer?(stream)
          require "stringio"
        elsif stream
          methods = methods - [:yaml]
        end
        select_methods(stream, FastStream, StreamWriter, methods)
        @methods = methods.uniq.freeze
      end

      def disable!
        [FastMethods, FastStrings, FastXML, FastUnicode, FastStream, FastKeys, FastHash, FastArray, FastQuery].each do |mod|
          mod.instance_methods(false).each { |name| mod.remove_method(name) }
        end
        @methods = [].freeze
      end

      def enabled?(name)
        @methods.include?(name)
      end

      def underscore?
        enabled?(:underscore)
      end

      def camelize?
        enabled?(:camelize)
      end

      # Ask Rails for the current rules. Locale fallback is thread-local,
      # and a reload can replace even the English rules object.
      def default_acronyms?
        ::ActiveSupport::Inflector.inflections.acronyms.empty?
      end

      def default_humans?
        rules = ::ActiveSupport::Inflector.inflections
        rules.humans.empty? && rules.acronyms.empty?
      end

      private

      def standard_keys?
        %i[deep_transform_keys _deep_transform_keys_in_object deep_stringify_keys deep_symbolize_keys
           stringify_keys symbolize_keys].all? { |name| rails_hash?(name, "hash/keys") }
      end

      def rails_hash?(name, source)
        impl = Hash.instance_method(name)
        impl = impl.super_method if impl.owner == FastKeys || impl.owner == FastHash
        impl && impl.owner == Hash && impl.source_location&.first&.end_with?("/active_support/core_ext/#{source}.rb")
      rescue NameError
        false
      end

      def standard_query?
        escape = ::CGI.method(:escape)
        return false unless escape.source_location.nil? &&
          %w[CGI::Escape CGI::EscapeExt CGI::Util].include?(escape.owner.name)
        [[Object, FastQuery], [Hash, FastHash], [Array, FastArray]].all? do |klass, mod|
          method = klass.instance_method(:to_query)
          method = method.super_method if method.owner == mod
          method && method.owner == klass &&
            method.source_location&.first&.end_with?("/active_support/core_ext/object/to_query.rb")
        end
      rescue NameError
        false
      end

      def standard_writer?(stream)
        return false unless stream.method_defined?(:yaml) && stream.method_defined?(:to_yaml)
        writer = stream.instance_method(:yaml)
        writer = writer.super_method if writer.owner == FastStream
        writer && writer.owner == ::Psych::Nodes::Node &&
          writer.source_location&.first&.end_with?("/psych/nodes/node.rb") &&
          writer == stream.instance_method(:to_yaml) &&
          writer.parameters == [[:opt, :io], [:opt, :options]]
      end

      # Some ERB implementations copy unchanged strings. Only skip the
      # original call when Rails itself returns the same plain ASCII object.
      def identity_escape?
        escape = ::ERB::Util.method(:unwrapped_html_escape)
        escape = escape.super_method if escape.owner == FastXML
        return false unless escape && escape.owner == ::ActiveSupport::CoreExt::ERBUtil
        [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].all? do |enc|
          input = String.new("issue_42", encoding: enc)
          escape.call(input).equal?(input) && escape.call(input.freeze).equal?(input)
        end
      end

      def select_methods(target, mod, source, methods)
        selected = methods & source.instance_methods(false)
        current = mod.instance_methods(false)
        (current - selected).each { |name| mod.remove_method(name) }
        (selected - current).each { |name| mod.define_method(name, source.instance_method(name)) }
        target.prepend(mod) unless selected.empty? || target < mod
      end
    end

    disable!
  end
end
