# frozen_string_literal: true

module BloodRuby
  module Inflector
    module UnicodeMethods
      def tidy_bytes(string, force = false)
        return super unless String === string && string.instance_of?(String)
        return string if string.empty? || string.ascii_only?
        return super if !force && string.valid_encoding?
        BloodRuby::Inflector.tidy_bytes(string, force) || super
      end
    end

    module StringMethods
      DEFAULT = Object.new.freeze
      private_constant :DEFAULT

      def blank?
        answer = BloodRuby::Inflector.blank?(self)
        return answer unless answer.nil?
        super
      end

      def squish
        BloodRuby::Inflector.squish(self) || super
      end

      def squish!
        return super if frozen?
        answer = BloodRuby::Inflector.squish(self)
        return super unless answer
        replace(answer)
      end

      def indent(amount, indent_string = nil, indent_empty_lines = false)
        BloodRuby::Inflector.indent(self, amount, indent_string, indent_empty_lines) || super
      end

      def indent!(amount, indent_string = nil, indent_empty_lines = false)
        return super if frozen?
        answer = BloodRuby::Inflector.indent(self, amount, indent_string, indent_empty_lines)
        return super unless answer
        replace(answer)
      end

      def strip_heredoc
        BloodRuby::Inflector.strip_heredoc(self) || super
      end

      def remove(*patterns)
        return super unless patterns.size == 1
        BloodRuby::Inflector.remove(self, patterns.first) || super
      end

      def remove!(*patterns)
        return super if frozen? || patterns.size != 1
        answer = BloodRuby::Inflector.remove(self, patterns.first)
        return super unless answer
        replace(answer)
      end

      def truncate(count, options = DEFAULT)
        return super unless options.equal?(DEFAULT)
        BloodRuby::Inflector.truncate(self, count) || super(count)
      end

      def truncate_bytes(count, omission: DEFAULT)
        return super unless omission.equal?(DEFAULT)
        BloodRuby::Inflector.truncate_bytes(self, count) || super(count)
      end

      def truncate_words(count, options = DEFAULT)
        return super unless options.equal?(DEFAULT)
        BloodRuby::Inflector.truncate_words(self, count) || super(count)
      end
    end

    module XMLMethods
      def xml_name_escape(name)
        BloodRuby::Inflector.xml_name(Symbol === name ? name.to_s : name) || super
      end
    end
  end
end
