# frozen_string_literal: true

require "ffi"

module BloodRuby
  # JRuby and TruffleRuby use their bundled FFI with the same Blood ABI
  # as the CRuby extension. Byte buffers may contain NULs.
  module Inflector
    module Native
      extend FFI::Library
      tuple = "#{FFI::Platform::ARCH}-#{FFI::Platform::OS}"
      directory = ENV.fetch("BLOOD_RUBY_INFLECTOR_LIB") do
        bundled = File.expand_path("native/#{tuple}", __dir__)
        spec = Gem.loaded_specs["blood-ruby-inflector"] if defined?(Gem)
        if File.directory?(bundled) || !spec
          bundled
        else
          File.join(spec.extension_dir, "blood_ruby/native", tuple)
        end
      end
      library = File.expand_path("libbru.#{FFI::Platform::LIBSUFFIX}", directory)
      raise LoadError, "build libbru for #{tuple} and set BLOOD_RUBY_INFLECTOR_LIB to its directory" unless File.file?(library)
      ffi_lib library

      # TruffleRuby's pointer binding accepts embedded NULs and pins the
      # private string copy. Its :buffer_in binding doesn't accept a String.
      pointer = RUBY_ENGINE == "truffleruby"
      input = [pointer ? :pointer : :buffer_in, :size_t]
      transform = input + [pointer ? :pointer : :buffer_out, :size_t]
      attach_function :bru_tidy_bytes, transform + [:uint8], :int64
      attach_function :bru_indent, transform + [:int64, :uint8], :int64
      attach_function :bru_remove, transform + input, :int64
      attach_function :bru_query_pair, transform + input, :int64
      attach_function :bru_html_escape_once, transform, :int64
      attach_function :bru_dasherize, transform, :int64
      attach_function :bru_truncate, transform + [:int64], :int64
      attach_function :bru_inflect_number, transform + [:uint8, :uint8], :int64
      attach_function :bru_blank, input, :int64
      attach_function :bru_xml_name, input, :int64
      attach_function :bru_xml_escape, transform, :int64
      attach_function :bru_underscore, transform, :int64
      attach_function :bru_camelize, transform + [:uint8], :int64
      attach_function :bru_nfc, transform, :int64
      attach_function :bru_non_ascii, transform, :int64
      attach_function :bru_interpolate, transform + input, :int64
      attach_function :bru_approximate, transform + input + input, :int64
      attach_function :bru_parameterize, transform + [:uint8, :uint8], :int64
      attach_function :bru_humanize, transform + [:uint8, :uint8], :int64
      attach_function :bru_titleize, transform + [:uint8], :int64
      attach_function :bru_byte_prefix, input + [:int64, :uint64], :int64
      attach_function :bru_character_prefix, input + [:int64, :uint64] + input, :int64
      attach_function :bru_word_prefix, input + [:int64] + input, :int64
      attach_function :bru_truncate_words, transform + [:int64], :int64
      attach_function :bru_truncate_bytes, transform + [:int64], :int64
      attach_function :bru_json_escape, transform, :int64
      attach_function :bru_squish, transform, :int64
      attach_function :bru_strip_heredoc, transform, :int64
      attach_function :bru_last_trap_code, [], :int32
    end
    private_constant :Native
    UNSUPPORTED = Object.new.freeze
    private_constant :UNSUPPORTED

    ENCODINGS = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze

    class << self
      # Hash and Array references have to stay on the owning Ruby heap.
      # Walk pairs directly instead of exporting objects through FFI.
      def deep_keys(input, symbols)
        return unless Hash === input
        result = copy_keys(input, symbols, 0)
        result unless UNSUPPORTED.equal?(result)
      end

      def query_pair(key, value)
        name = snapshot(key)
        field = snapshot(value)
        return unless name && field
        capacity = name.bytesize + field.bytesize + 64
        return if capacity > 0x7fff_ffff
        pair = with_buffer(:bru_query_pair, name, name.bytesize, capacity, field, field.bytesize)
        pair&.force_encoding(Encoding::UTF_8)
      end

      def tidy_bytes(word, force)
        s = snapshot(word)
        return unless s && s.encoding == Encoding::UTF_8
        return word if s.ascii_only?
        return s if !force && s.valid_encoding?
        n = s.bytesize
        return if n > 0x7fff_ffff - 128
        with_buffer(:bru_tidy_bytes, s, n, n + 128, force ? 1 : 0, nil)
      end

      def indent(word, amount, prefix, empty_lines)
        return unless Integer === amount && amount.between?(1, 1024)
        marker = 0
        unless prefix.nil?
          s = snapshot(prefix)
          return unless s && s.bytesize == 1
          marker = s.getbyte(0)
          return unless marker.between?(1, 127)
        end
        transform(word, :bru_indent, amount, empty_lines ? marker + 128 : marker)
      end

      def remove(word, pattern)
        s = snapshot(pattern)
        return unless s && s.encoding == Encoding::UTF_8 && s.valid_encoding? && s.bytesize.between?(1, 32)
        transform(word, :bru_remove, s, s.bytesize)
      end

      def truncate(word, count)
        return unless Integer === count && count.between?(3, 0x7fff_ffff)
        transform(word, :bru_truncate, count)
      end

      def dasherize(word)
        transform(word, :bru_dasherize)
      end

      def html_escape_once(word)
        transform(word, :bru_html_escape_once)
      end

      def same_rules?(rules, expected)
        return false unless Array === rules && rules.instance_of?(Array) && rules.size == expected.size
        same_pairs?(rules, expected)
      end

      def inflect_number(word, plural, defaults)
        transform(word, :bru_inflect_number, plural ? 1 : 0, defaults ? 1 : 0)
      end

      def underscore(word)
        transform(word, :bru_underscore)
      end

      def camelize(word, upper)
        transform(word, :bru_camelize, upper ? 1 : 0)
      end

      def humanize(word, capitalize, keep_id)
        transform(word, :bru_humanize, capitalize ? 1 : 0, keep_id ? 1 : 0)
      end

      def titleize(word, keep_id)
        transform(word, :bru_titleize, keep_id ? 1 : 0)
      end

      def interpolate(word, values)
        s = utf8_snapshot(word)
        return unless s && values.instance_of?(Hash) && values.singleton_methods.empty?
        return word unless s.include?("%")
        return if values.size > 32 || s.bytesize > 0x7fff_ff00
        packed = +"".b
        values.each_pair do |key, value|
          return unless key.instance_of?(Symbol) && key.name.ascii_only? && !key.name.include?("\0")
          case value
          when String
            return unless (text = utf8_snapshot(value))
          when Integer, TrueClass, FalseClass, NilClass
            text = value.to_s
          else
            return
          end
          return if value.respond_to?(:call) || text.include?("\0")
          packed << key.name << 0 << text.b << 0
        end
        result = with_buffer(:bru_interpolate, s, s.bytesize, s.bytesize+128, packed, nil)
        result.equal?(:unchanged) ? word : result
      end

      def nfc(word)
        transform(word, :bru_nfc)
      end

      def approximate(word, rules, replacement)
        s = utf8_snapshot(word)
        return unless s && rules.instance_of?(Hash) && rules.singleton_methods.empty? &&
          rules.default_proc.nil? && rules.default.nil? && replacement.instance_of?(String)
        n = s.bytesize
        return if n > 0x1fff_ffff
        keys = with_buffer(:bru_non_ascii, s, n, 256, nil, nil)
        return unless keys
        return s if keys.empty?

        values = +"".b
        factor = 1
        keys.each_char do |key|
          entry = rules[key] || replacement
          return unless entry.instance_of?(String)
          value = String.new(entry)
          return unless ENCODINGS.include?(value.encoding) && value.ascii_only? &&
            value.bytesize <= 8 && !value.include?("\0")
          values << value << 0
          growth = (value.bytesize + key.bytesize - 1) / key.bytesize
          factor = growth if growth > factor
        end
        with_buffer(:bru_approximate, s, n, n * factor, keys, values)
      end

      def parameterize(word, separator, preserve_case)
        return unless plain?(separator)
        code = case separator
               when "-" then 45
               when "_" then 95
               when "" then 0
               else return
               end
        transform(word, :bru_parameterize, code, preserve_case ? 1 : 0)
      end

      def truncate_words(word, count)
        return unless Integer === count && count.between?(1, 100_000)
        transform(word, :bru_truncate_words, count)
      end

      def truncate_bytes(word, count)
        return unless Integer === count && count.between?(0, 0x7fff_ffff)
        transform(word, :bru_truncate_bytes, count)
      end

      def truncate_with(word, count, omission, separator)
        return unless Integer === count && count.between?(0, 0x7fff_ffff)
        text = utf8_snapshot(word)
        suffix = utf8_snapshot(omission)
        delim = separator.nil? ? "" : utf8_snapshot(separator)
        return unless text && suffix && delim
        size = Native.bru_character_prefix(text, text.bytesize, count, suffix.length, delim, delim.bytesize)
        append_omission(text, size, suffix)
      end

      def truncate_words_with(word, count, omission, separator)
        return unless Integer === count && count.between?(1, 100_000)
        text = utf8_snapshot(word)
        suffix = utf8_snapshot(omission)
        delim = separator.nil? ? "" : utf8_snapshot(separator)
        return unless text && suffix && delim && (separator.nil? || !delim.empty?)
        size = Native.bru_word_prefix(text, text.bytesize, count, delim, delim.bytesize)
        append_omission(text, size, suffix)
      end

      def truncate_bytes_with(word, count, omission)
        return unless Integer === count && count.between?(0, 0x7fff_ffff)
        text = utf8_snapshot(word)
        suffix = utf8_snapshot(omission)
        return unless text && suffix
        size = Native.bru_byte_prefix(text, text.bytesize, count, suffix.bytesize)
        append_omission(text, size, suffix)
      end

      def json_escape(word)
        transform(word, :bru_json_escape)
      end

      def blank?(word)
        source = snapshot(word)
        return unless source && valid_text?(source)
        answer = Native.bru_blank(source, source.bytesize)
        answer == 1 if Native.bru_last_trap_code.zero? && answer >= 0
      end

      def xml_name(word)
        source = snapshot(word)
        return unless source
        answer = Native.bru_xml_name(source, source.bytesize)
        word if Native.bru_last_trap_code.zero? && answer == 1
      end

      def xml_name_escape(word)
        result = transform(word, :bru_xml_escape)
        result && result.empty? ? word : result
      end

      def squish(word)
        transform(word, :bru_squish)
      end

      def strip_heredoc(word)
        transform(word, :bru_strip_heredoc)
      end

      private

      def copy_keys(input, symbols, depth)
        case input
        when Hash
          return UNSUPPORTED unless depth < 48 && input.instance_of?(Hash) && input.singleton_methods.empty?
          result = {}
          input.each_pair do |key, value|
            return UNSUPPORTED unless Symbol === key || (String === key && key.instance_of?(String))
            # Use the Ruby conversion directly. Listing every key's singleton
            # methods allocates on the hot path and misses Symbol overrides.
            if symbols
              begin
                key = key.to_sym
              rescue StandardError
                # ActiveSupport retains keys that cannot be symbolized.
              end
            else
              key = Symbol === key ? key.name : key.to_s
            end
            child = copy_keys(value, symbols, depth + 1)
            return UNSUPPORTED if UNSUPPORTED.equal?(child)
            result[key] = child
          end
          result
        when Array
          return UNSUPPORTED unless depth < 48 && input.instance_of?(Array) && input.singleton_methods.empty?
          input.map do |value|
            child = copy_keys(value, symbols, depth + 1)
            return UNSUPPORTED if UNSUPPORTED.equal?(child)
            child
          end
        else
          input
        end
      end

      def same_pairs?(rules, expected)
        # Array#== recurses through each pair. Compare the two fields
        # directly so the JIT can specialize this loop. Replacements can
        # be edited in place after installation, even without a size change.
        i = 0
        while i < expected.size
          pair = rules[i]
          saved = expected[i]
          return false unless pair.instance_of?(Array) && pair.size == 2 && pair[0].equal?(saved[0]) &&
                              (saved[1].equal?(pair[1]) || same_replacement?(pair[1], saved[1]))
          i += 1
        end
        true
      end

      def same_replacement?(live, saved)
        live.instance_of?(String) && saved.encoding == live.encoding && saved == live
      end

      def plain?(s)
        String === s && s.instance_of?(String) && s.singleton_methods.empty? &&
          s.instance_variables.empty? && ENCODINGS.include?(s.encoding)
      end

      # JRuby has concurrent writers. Compute the length on a private
      # byte snapshot and keep the original object out of the native call.
      def snapshot(s)
        String.new(s) if plain?(s)
      end

      def utf8_snapshot(value)
        text = snapshot(value)
        text if text && text.encoding == Encoding::UTF_8 && text.valid_encoding?
      end

      def append_omission(text, size, suffix)
        return unless Native.bru_last_trap_code.zero? && size.between?(0, text.bytesize)
        size == text.bytesize ? text : text.byteslice(0, size) << suffix
      end

      def valid_text?(s)
        s.encoding == Encoding::UTF_8 ? s.valid_encoding? : s.ascii_only?
      end

      def transform(word, operation, a = nil, b = nil)
        s = snapshot(word)
        return unless s
        return if operation == :bru_parameterize && s.encoding == Encoding::BINARY
        case operation
        when :bru_nfc, :bru_indent, :bru_truncate_bytes, :bru_truncate, :bru_html_escape_once, :bru_remove
          return unless s.encoding == Encoding::UTF_8 && s.valid_encoding?
        when :bru_xml_escape, :bru_squish, :bru_strip_heredoc, :bru_truncate_words, :bru_json_escape, :bru_dasherize
          return unless valid_text?(s)
        end
        n = s.bytesize
        capacity = case operation
                   when :bru_underscore, :bru_camelize, :bru_titleize then n * 2
                   when :bru_truncate_words, :bru_inflect_number then n + 3
                   when :bru_truncate_bytes then n < a ? n : a
                   when :bru_truncate then n < a * 4 ? n : a * 4
                   when :bru_indent, :bru_json_escape, :bru_html_escape_once then n + 128
                   else n
                   end
        return if capacity > 0x7fff_ffff
        result = with_buffer(operation, s, n, capacity, a, b)
        result.freeze if result && operation == :bru_strip_heredoc && word.frozen?
        result
      end

      # Each call owns its output, including recursive retries. TruffleRuby's
      # block form releases the buffer even if reading the result raises.
      if RUBY_ENGINE == "truffleruby"
        def with_buffer(operation, s, n, capacity, a, b)
          FFI::Buffer.new_out(:uint8, capacity.zero? ? 1 : capacity, false) do |buffer|
            convert(operation, s, n, capacity, a, b, buffer)
          end
        end
      else
        def with_buffer(operation, s, n, capacity, a, b)
          buffer = FFI::Buffer.new_out(:uint8, capacity.zero? ? 1 : capacity)
          convert(operation, s, n, capacity, a, b, buffer)
        end
      end

      def convert(operation, s, n, capacity, a, b, buffer)
        size = case operation
               when :bru_tidy_bytes then Native.bru_tidy_bytes(s, n, buffer, capacity, a)
               when :bru_indent then Native.bru_indent(s, n, buffer, capacity, a, b)
               when :bru_truncate then Native.bru_truncate(s, n, buffer, capacity, a)
               when :bru_html_escape_once then Native.bru_html_escape_once(s, n, buffer, capacity)
               when :bru_dasherize then Native.bru_dasherize(s, n, buffer, capacity)
               when :bru_query_pair then Native.bru_query_pair(s, n, buffer, capacity, a, b)
               when :bru_remove then Native.bru_remove(s, n, buffer, capacity, a, b)
               when :bru_inflect_number then Native.bru_inflect_number(s, n, buffer, capacity, a, b)
               when :bru_underscore then Native.bru_underscore(s, n, buffer, capacity)
               when :bru_camelize then Native.bru_camelize(s, n, buffer, capacity, a)
               when :bru_interpolate then Native.bru_interpolate(s, n, buffer, capacity, a, a.bytesize)
               when :bru_nfc then Native.bru_nfc(s, n, buffer, capacity)
               when :bru_non_ascii then Native.bru_non_ascii(s, n, buffer, capacity)
               when :bru_approximate then Native.bru_approximate(s, n, buffer, capacity, a, a.bytesize, b, b.bytesize)
               when :bru_parameterize then Native.bru_parameterize(s, n, buffer, capacity, a, b)
               when :bru_humanize then Native.bru_humanize(s, n, buffer, capacity, a, b)
               when :bru_titleize then Native.bru_titleize(s, n, buffer, capacity, a)
               when :bru_truncate_words then Native.bru_truncate_words(s, n, buffer, capacity, a)
               when :bru_truncate_bytes then Native.bru_truncate_bytes(s, n, buffer, capacity, a)
               when :bru_xml_escape then Native.bru_xml_escape(s, n, buffer, capacity)
               when :bru_json_escape then Native.bru_json_escape(s, n, buffer, capacity)
               when :bru_squish then Native.bru_squish(s, n, buffer, capacity)
               when :bru_strip_heredoc then Native.bru_strip_heredoc(s, n, buffer, capacity)
               end
        return unless Native.bru_last_trap_code.zero?
        return :unchanged if operation == :bru_interpolate && size == -2
        return if size < 0
        if size > capacity
          # The private snapshot makes the reported length exact on retry.
          first = operation == :bru_query_pair ? n + b + 64 : n + 128
          return unless capacity == first && size <= 0x7fff_ffff
          bound = case operation
                  when :bru_interpolate then n + a.bytesize * 64
                  when :bru_query_pair then (n + b) * 3 + 1
                  when :bru_tidy_bytes then n * 3
                  when :bru_indent then n * (a + 1)
                  when :bru_json_escape, :bru_html_escape_once then n * 6
                  else return
                  end
          return if size > bound
          return with_buffer(operation, s, n, size, a, b)
        end
        buffer.get_bytes(0, size).force_encoding(s.encoding)
      end
    end
  end
end

require_relative "inflector_methods"
