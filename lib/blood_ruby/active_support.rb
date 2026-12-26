# frozen_string_literal: true

require "active_support/inflector"
require "blood_ruby/inflector"

module BloodRuby
  module Inflector::XMLMethods
    def json_escape(s)
      result = BloodRuby::Inflector.json_escape(s)
      return super unless result
      s.html_safe? ? result.html_safe : result
    end
  end

  # Install during application initialization. Removing a method from the
  # prepended module restores the original owner without a forwarding call.
  module ActiveSupport
    METHODS = %i[underscore camelize humanize titleize parameterize
                 blank? squish squish! strip_heredoc truncate_words truncate_bytes xml_name_escape json_escape].freeze
    # Very short calls can cost more over FFI than Ruby's own matchers.
    # Keep them available for explicit selection and backend comparisons.
    DEFAULTS = case RUBY_ENGINE
               when "ruby" then METHODS
               when "truffleruby" then %i[underscore humanize titleize squish squish! strip_heredoc truncate_bytes].freeze
               else (METHODS - %i[blank? xml_name_escape json_escape]).freeze
               end
    module FastMethods; end
    module FastStrings; end
    module FastXML; end

    module Naming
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
        require "active_support/core_ext/object/blank" if methods.intersect?([:blank?, :xml_name_escape])
        require "active_support/core_ext/string/filters" if methods.intersect?([:squish, :squish!, :truncate_words, :truncate_bytes])
        require "active_support/core_ext/string/strip" if methods.include?(:strip_heredoc)
        require "active_support/core_ext/erb/util" if methods.include?(:xml_name_escape)
        require "active_support/core_ext/string/output_safety" if methods.include?(:json_escape)
        ::ActiveSupport::Inflector.inflections(:en) { |rules| @english = rules }
        # Rails 8.1 uses a dedicated English instance ahead of locale fallbacks.
        @direct_english = ::ActiveSupport::Inflector::Inflections.instance_variable_defined?(:@__en_instance__)
        select_methods(::ActiveSupport::Inflector.singleton_class, FastMethods, Naming, methods)
        select_methods(String, FastStrings, Inflector::StringMethods, methods)
        select_methods(defined?(::ERB::Util) && ::ERB::Util.singleton_class, FastXML, Inflector::XMLMethods, methods)
        @methods = methods.uniq.freeze
      end

      def disable!
        [FastMethods, FastStrings, FastXML].each do |mod|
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

      # Rails 7.2 and 8.0 search thread-local I18n fallbacks for every
      # lookup. The public :en rule object wins whenever English is first.
      # Read the live table on every call as clear can replace the hash.
      def default_acronyms?
        @english.acronyms.empty? && (@direct_english || ::I18n.fallbacks[:en].first == :en)
      end

      def default_humans?
        @english.humans.empty? && default_acronyms?
      end

      private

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
