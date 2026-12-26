# frozen_string_literal: true

require "active_support/inflector"
require "blood_ruby/inflector"

module BloodRuby
  # Install during application initialization. Removing a method from the
  # prepended module restores the original owner without a forwarding call.
  module ActiveSupport
    METHODS = [:underscore, :camelize, :blank?, :squish, :strip_heredoc, :xml_name_escape].freeze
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
    end

    class << self
      def install!(*methods)
        methods = METHODS if methods.empty?
        methods.each do |name|
          raise ArgumentError, "unsupported method #{name.inspect}" unless METHODS.include?(name)
        end
        require "active_support/core_ext/object/blank" if methods.intersect?([:blank?, :xml_name_escape])
        require "active_support/core_ext/string/filters" if methods.include?(:squish)
        require "active_support/core_ext/string/strip" if methods.include?(:strip_heredoc)
        require "active_support/core_ext/erb/util" if methods.include?(:xml_name_escape)
        ::ActiveSupport::Inflector.inflections(:en) { |rules| @english = rules }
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
        @english.acronyms.empty? && ::I18n.fallbacks[:en].first == :en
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
