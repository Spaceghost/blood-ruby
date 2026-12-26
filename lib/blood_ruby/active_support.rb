# frozen_string_literal: true

require "active_support/inflector"
require "blood_ruby/inflector"

module BloodRuby
  # Installation is explicit. Only the module API used by String's Rails
  # extensions changes. A custom acronym table takes effect immediately.
  module ActiveSupport
    METHODS = [:underscore, :camelize].freeze

    module FastMethods
      def underscore(camel_cased_word)
        if BloodRuby::ActiveSupport.underscore? && camel_cased_word.instance_of?(String) &&
            inflections.acronyms.empty?
          result = BloodRuby::Inflector.underscore(camel_cased_word)
          return result unless result.nil?
        end
        super
      end

      def camelize(term, uppercase_first_letter = true)
        if BloodRuby::ActiveSupport.camelize? && term.instance_of?(String) && !term.empty? &&
            inflections.acronyms.empty?
          upper = uppercase_first_letter && uppercase_first_letter != :lower
          result = BloodRuby::Inflector.camelize(term, upper)
          return result unless result.nil?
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
        unless @installed
          ::ActiveSupport::Inflector.singleton_class.prepend(FastMethods)
          @installed = true
        end
        @methods = methods.freeze
      end

      def disable!
        @methods = [].freeze
      end

      def underscore?
        @methods.include?(:underscore)
      end

      def camelize?
        @methods.include?(:camelize)
      end
    end

    disable!
  end
end
