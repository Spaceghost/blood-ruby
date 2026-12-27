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
    METHODS << :transliterate if Inflector.respond_to?(:nfc) && Inflector.respond_to?(:approximate)
    # Short names and messages can cost more to marshal than to process in Ruby.
    FFI_BACKEND = %w[jruby truffleruby].include?(RUBY_ENGINE)
    FFI_TRANSLITERATION = FFI_BACKEND
    ASCII_COPY = Inflector.respond_to?(:ascii_copy)
    METHODS << :interpolate_hash if Inflector.respond_to?(:interpolate)
    METHODS << :tag_options if Inflector.respond_to?(:tag_attributes)
    METHODS.concat(HASH_METHODS)
    if FFI_BACKEND && Inflector.respond_to?(:query_pair)
      # Rails still walks containers, sorts keys and dispatches nil and
      # user-defined to_query methods. Only join ordinary leaf pairs here.
      module Inflector::QueryMethods
        def to_query(key)
          name = key.to_param
          escape = ::CGI.method(:escape)
          unless escape == BloodRuby::ActiveSupport.query_escape &&
              String === name && name.instance_of?(String) && name.singleton_methods.empty? &&
              name.encoding.ascii_compatible?
            return "#{::CGI.escape(name)}=#{::CGI.escape(to_param.to_s)}"
          end
          # The value callback may mutate the key or replace CGI.escape.
          name = String.new(name) unless name.frozen?
          value = to_param.to_s
          if ::CGI.method(:escape) == escape
            pair = BloodRuby::Inflector.query_pair(name, value)
            return pair if pair
          end
          "#{escape.call(name)}=#{::CGI.escape(value)}"
        end
      end
    end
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
                 %i[pluralize singularize underscore humanize titleize transliterate interpolate_hash
                    squish squish! indent indent! strip_heredoc truncate_words truncate_bytes
                    tidy_bytes xml_name_escape to_query].freeze
               else
                 %i[pluralize singularize underscore camelize humanize titleize parameterize transliterate interpolate_hash
                    blank? squish squish! indent indent! strip_heredoc truncate_words truncate_bytes
                    tidy_bytes xml_name_escape].freeze
               end
    module FastMethods; end
    module FastStrings; end
    module FastXML; end
    module FastUnicode; end
    module FastTransliteration; end
    module FastInterpolation; end
    module FastTags; end
    module FastStream; end
    module FastKeys; end
    module FastHash; end
    module FastArray; end
    module FastQuery; end

    module PlainAttributes
      def tag_options(options, escape = true)
        return super unless escape
        helper = ::ActionView::Helpers::TagHelper
        rendered = BloodRuby::Inflector.tag_attributes(self, helper::TagBuilder, options, helper::TAG_TYPES)
        return super if rendered.nil?
        rendered || nil
      end
    end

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

    # Keep I18n.interpolate in charge of reserved keys and argument
    # validation. Intercept only its stock pattern scanner. The patterns
    # array is mutable, so compare the current entries for every call.
    module Interpolation
      def interpolate_hash(string, values)
        if FFI_BACKEND
          # Packing the arguments pays off on repeated substitutions. A long
          # paragraph with one placeholder still runs faster through I18n.
          # Inspect a plain copy so overrides and encodings stay with I18n.
          return super unless String === string
          probe = String.new(string)
          return super if probe.bytesize < 96 || probe.force_encoding(Encoding::BINARY).count("%") < 10
        end
        patterns = ::I18n.config.interpolation_patterns
        if patterns.instance_of?(Array) && patterns == ::I18n::DEFAULT_INTERPOLATION_PATTERNS
          result = BloodRuby::Inflector.interpolate(string, values)
          return result unless result.nil?
        end
        super
      end
    end

    # Leave locale selection, backend lookup, Proc rules and custom
    # transliterators to I18n. Batch only its ordinary Hash lookup.
    module Approximation
      def transliterate(string, replacement = nil)
        return super if FFI_TRANSLITERATION && String === string && string.bytesize < 192
        klass = ::I18n::Backend::Transliterator::HashTransliterator
        return super unless instance_of?(klass) && method(:approximations).owner == klass
        fallback = replacement || ::I18n::Backend::Transliterator::DEFAULT_REPLACEMENT_CHAR
        result = BloodRuby::Inflector.approximate(string, @approximations, fallback)
        result || super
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

      def transliterate(string, replacement = "?", locale: nil)
        if ASCII_COPY
          copy = BloodRuby::Inflector.ascii_copy(string)
          return copy if copy
        end
        return super unless String === string && string.instance_of?(String) && string.encoding == Encoding::UTF_8
        return string.dup if string.ascii_only?
        return super if FFI_TRANSLITERATION && string.bytesize < 192

        clean = ::ActiveSupport::Multibyte::Unicode.tidy_bytes(string.dup)
        text = BloodRuby::Inflector.nfc(clean) || clean.unicode_normalize(:nfc)
        result = ::I18n.transliterate(text, replacement: replacement, locale: locale)
        result.encode!(Encoding::UTF_8, invalid: :replace, undef: :replace) unless result.encoding == Encoding::UTF_8
        result
      end

      def parameterize(string, separator: "-", preserve_case: false, locale: nil)
        unless String === string && !string.ascii_only?
          result = BloodRuby::Inflector.parameterize(string, separator, preserve_case)
          return result || super
        end
        return super unless string.instance_of?(String) && string.encoding == Encoding::UTF_8 &&
          String === separator && separator.instance_of?(String) && separator.encoding == Encoding::UTF_8 &&
          (separator == "-" || separator == "_" || separator.empty?)
        return super if FFI_TRANSLITERATION && string.bytesize < 192

        # I18n may call a user Proc and retain its result. Invoke it once
        # and preserve the identity and frozen state of the returned text.
        text = transliterate(string, locale: locale)
        result = BloodRuby::Inflector.parameterize(text, separator, preserve_case)
        return text.replace(result) if result

        # Custom translations may still contain non-ASCII letters.
        text.gsub!(/[^a-z0-9\-_]+/i, separator)
        unless separator.empty?
          text.squeeze!(separator)
          text.delete_prefix!(separator)
          text.delete_suffix!(separator)
        end
        text.downcase! unless preserve_case
        text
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
      attr_reader :query_escape if FFI_BACKEND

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
        if methods.include?(:interpolate_hash)
          require "i18n"
          methods = methods - [:interpolate_hash] unless standard_interpolation?
        end
        select_methods(defined?(::I18n) && ::I18n.singleton_class, FastInterpolation, Interpolation, methods)
        translator = nil
        if methods.include?(:transliterate)
          if RUBY_ENGINE == "blood-ruby" || rails_transliteration?
            translator = standard_transliterator
          else
            methods = methods - [:transliterate]
          end
        end
        select_methods(translator, FastTransliteration, Approximation, translator ? methods : [])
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
        configure_view if METHODS.include?(:tag_options)
        @methods
      end

      def disable!
        [FastMethods, FastStrings, FastXML, FastUnicode, FastTransliteration, FastInterpolation, FastTags, FastStream, FastKeys, FastHash, FastArray, FastQuery].each do |mod|
          mod.instance_methods(false).each { |name| mod.remove_method(name) }
        end
        @methods = [].freeze
      end

      def enabled?(name)
        @methods.include?(name)
      end

      # ActiveSupport can run without Action View. Register once without
      # booting a view stack, and honor later disable!/install! calls.
      def configure_view
        if !enabled?(:tag_options)
          select_methods(nil, FastTags, PlainAttributes, [])
        elsif @view_builder
          install_tags(@view_builder)
        elsif !@view_hook
          require "active_support/lazy_load_hooks"
          @view_hook = true
          ::ActiveSupport.on_load(:action_view) do
            BloodRuby::ActiveSupport.install_tags(::ActionView::Helpers::TagHelper::TagBuilder)
          end
        end
      end

      def install_tags(klass)
        @view_builder = klass
        return unless enabled?(:tag_options)
        standard = [:tag_options, :tag_option, :boolean_tag_option].all? do |name|
          # Rails 8.1 made both leaf helpers private.
          next false unless klass.method_defined?(name) || (name != :tag_options && klass.private_method_defined?(name))
          method = klass.instance_method(name)
          method = method.super_method if method.owner == FastTags
          method && method.owner == klass && method.source_location&.first&.end_with?("/action_view/helpers/tag_helper.rb")
        end
        standard &&= [:xml_name_escape, :unwrapped_html_escape].all? do |name|
          next false unless ::ERB::Util.respond_to?(name)
          method = ::ERB::Util.method(name)
          method = method.super_method if method.owner == FastXML
          method && method.source_location&.first&.end_with?("/active_support/core_ext/erb/util.rb")
        end
        standard &&= defined?(::ActionView::Helpers::TagHelper::TAG_TYPES)
        @methods = (@methods - [:tag_options]).freeze unless standard
        select_methods(klass, FastTags, PlainAttributes, @methods)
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

      def rails_transliteration?
        normalizer = String.instance_method(:unicode_normalize)
        return false unless normalizer.owner == String
        return false if RUBY_ENGINE == "ruby" && normalizer.source_location
        method = ::ActiveSupport::Inflector.method(:transliterate)
        method = method.super_method if method.owner == FastMethods
        method && method.owner == ::ActiveSupport::Inflector &&
          method.source_location&.first&.end_with?("/active_support/inflector/transliterate.rb") &&
          method.parameters == [[:req, :string], [:opt, :replacement], [:key, :locale]]
      end

      def standard_interpolation?
        return false unless defined?(::I18n::DEFAULT_INTERPOLATION_PATTERNS) && ::I18n.respond_to?(:interpolate_hash)
        return true if RUBY_ENGINE == "blood-ruby"
        meth = ::I18n.method(:interpolate_hash)
        meth = meth.super_method if meth.owner == FastInterpolation
        meth && meth.owner == ::I18n.singleton_class &&
          meth.source_location&.first&.end_with?("/i18n/interpolate/ruby.rb") &&
          meth.parameters == [[:req, :string], [:req, :values]]
      end

      def standard_transliterator
        return unless defined?(::I18n::Backend::Transliterator::HashTransliterator) &&
          defined?(::I18n::Backend::Transliterator::DEFAULT_REPLACEMENT_CHAR)
        klass = ::I18n::Backend::Transliterator::HashTransliterator
        return klass if RUBY_ENGINE == "blood-ruby"
        return unless klass.private_method_defined?(:approximations)
        [:transliterate, :approximations].each do |name|
          method = klass.instance_method(name)
          method = method.super_method if method.owner == FastTransliteration
          return unless method && method.owner == klass &&
            method.source_location&.first&.end_with?("/i18n/backend/transliterator.rb")
        end
        klass
      end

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
        if RUBY_ENGINE == "truffleruby"
          # Only the CGI implementation shipped with this interpreter.
          require "rbconfig"
          path = File.join(RbConfig::CONFIG.fetch("rubylibdir"), "cgi", "escape.rb")
          return false unless escape.owner.name == "CGI::Escape" && escape.source_location&.first == path
        else
          return false unless escape.source_location.nil? &&
            %w[CGI::Escape CGI::EscapeExt CGI::Util].include?(escape.owner.name)
        end
        @query_escape = escape if FFI_BACKEND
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
