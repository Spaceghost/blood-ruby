# frozen_string_literal: true

module BloodRuby
  module Inflector
    module UnicodeMethods
      def tidy_bytes(string, force = false)
        # Rails returns the receiver unchanged here. Keep this branch
        # small for JITs and evaluate user-supplied predicates only once.
        return string if string.empty? || string.ascii_only?
        if String === string && string.instance_of?(String) && (force || !string.valid_encoding?)
          result = BloodRuby::Inflector.tidy_bytes(string, force)
          return result if result
        end
        return recode_windows1252_chars(string) if force
        string.scrub { |bad| recode_windows1252_chars(bad) }
      end
    end

    if RUBY_ENGINE == "blood-ruby" && respond_to?(:shallow_keys)
      module QueryMethods
        def to_query(key)
          name = key.to_param
          unless String === name && name.instance_of?(String)
            return "#{CGI.escape(name)}=#{CGI.escape(to_param.to_s)}"
          end
          # to_param may edit the original key before returning its value.
          name = name.dup unless name.frozen?
          value = to_param.to_s
          BloodRuby::Inflector.query_pair(name, value) || "#{CGI.escape(name)}=#{CGI.escape(value)}"
        end
      end

      module HashMethods
        def stringify_keys
          BloodRuby::Inflector.shallow_keys(self, false) || super
        end

        def symbolize_keys
          BloodRuby::Inflector.shallow_keys(self, true) || super
        end

        def deep_dup
          BloodRuby::Inflector.duplicate_hash(self) || super
        end
      end
    end

    module StringMethods
      DEFAULT = Object.new.freeze
      private_constant :DEFAULT

      if RUBY_ENGINE == "jruby"
        # A printable leading byte in an ASCII-only string rules out
        # whitespace. Keep Rails' empty? dispatch and encoding exceptions.
        def blank?
          return super unless instance_of?(String) && ascii_only? && (byte = getbyte(0)) && byte > 32
          empty? || false
        end
      else
        def blank?
          answer = BloodRuby::Inflector.blank?(self)
          return answer unless answer.nil?
          super
        end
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
        return BloodRuby::Inflector.truncate(self, count) || super(count) if options.equal?(DEFAULT)
        return super unless Hash === options && options.instance_of?(Hash) && !options.default_proc &&
          options.singleton_methods.empty? && BloodRuby::Inflector.respond_to?(:truncate_with)
        BloodRuby::Inflector.truncate_with(self, count, options[:omission] || "...", options[:separator] || nil) || super
      end

      def truncate_bytes(count, omission: DEFAULT)
        return BloodRuby::Inflector.truncate_bytes(self, count) || super(count) if omission.equal?(DEFAULT)
        return super unless BloodRuby::Inflector.respond_to?(:truncate_bytes_with)
        BloodRuby::Inflector.truncate_bytes_with(self, count, omission || "") || super
      end

      if RUBY_ENGINE == "truffleruby"
        # Truffle compiles the fixed regexp and small String#index loops
        # efficiently. Avoid both a dynamic regexp and several FFI buffers.
        def truncate_words(count, options = DEFAULT)
          unless Integer === count && count.between?(1, 100_000) &&
              instance_of?(String) && encoding == Encoding::UTF_8 && valid_encoding? &&
              singleton_methods.empty?
            return super(count) if options.equal?(DEFAULT)
            return super
          end
          separator = nil
          suffix = "..."
          unless options.equal?(DEFAULT)
            return super unless Hash === options && options.instance_of?(Hash) &&
              !options.default_proc && options.singleton_methods.empty?
            separator = options[:separator] || nil
            suffix = options[:omission] || suffix
            return super unless String === suffix && suffix.instance_of?(String) && suffix.encoding == Encoding::UTF_8
          end
          # Repeated character indexing on a long multibyte string can
          # rescan its prefix. Use Blood's one-pass byte scan for long cuts.
          if count > 16
            return BloodRuby::Inflector.truncate_words(self, count) || super(count) if options.equal?(DEFAULT)
            return BloodRuby::Inflector.truncate_words_with(self, count, suffix, separator) || super
          end
          at = 0
          if separator
            return super unless String === separator && separator.instance_of?(String) && !separator.empty? &&
              separator.encoding == Encoding::UTF_8 && separator.valid_encoding? && separator.singleton_methods.empty?
            size = separator.length
            while true
              offset = index(separator, at + 1)
              return dup unless offset
              count -= 1
              return self[0, offset] + suffix if count.zero?
              at = offset + size
            end
          else
            while true
              offset = index(/\s+/, at + 1)
              return dup unless offset
              count -= 1
              return self[0, offset] + suffix if count.zero?
              at = Regexp.last_match.end(0)
            end
          end
        end
      else
        def truncate_words(count, options = DEFAULT)
          return BloodRuby::Inflector.truncate_words(self, count) || super(count) if options.equal?(DEFAULT)
          return super unless Hash === options && options.instance_of?(Hash) && !options.default_proc &&
            options.singleton_methods.empty? && BloodRuby::Inflector.respond_to?(:truncate_words_with)
          sep = options[:separator] || nil
          # Limit repeated character indexing to short sequences of literal delimiters.
          if RUBY_ENGINE == "jruby" && sep && Integer === count && count.between?(1, 16) &&
              String === sep && sep.instance_of?(String) && !sep.empty? && sep.encoding == Encoding::UTF_8 &&
              instance_of?(String) && encoding == Encoding::UTF_8 && valid_encoding? && sep.valid_encoding? &&
              singleton_methods.empty? && sep.singleton_methods.empty?
            at = 0
            size = sep.length
            while true
              offset = index(sep, at + 1)
              return dup unless offset
              count -= 1
              return self[0, offset] + (options[:omission] || "...") if count.zero?
              at = offset + size
            end
          end
          BloodRuby::Inflector.truncate_words_with(self, count, options[:omission] || "...", sep) || super
        end
      end
    end

    module XMLMethods
      if RUBY_ENGINE == "blood-ruby"
        def xml_name_escape(name)
          BloodRuby::Inflector.xml_name_escape(Symbol === name ? name.to_s : name) || super
        end
      else
        # Keep the original object for valid names without crossing FFI.
        # Only send names needing substitutions to the Blood scanner.
        def xml_name_escape(name)
          word = name.to_s
          return "" if word.blank?
          return word if word.match?(::ERB::Util::SAFE_XML_TAG_NAME_REGEXP)
          BloodRuby::Inflector.xml_name_escape(word) || super(word)
        end
      end
    end
  end
end
