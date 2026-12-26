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
      attach_function :bru_blank, input, :int64
      attach_function :bru_xml_name, input, :int64
      attach_function :bru_underscore, transform, :int64
      attach_function :bru_camelize, transform + [:uint8], :int64
      attach_function :bru_parameterize, transform + [:uint8, :uint8], :int64
      attach_function :bru_humanize, transform + [:uint8, :uint8], :int64
      attach_function :bru_titleize, transform + [:uint8], :int64
      attach_function :bru_truncate_words, transform + [:int64], :int64
      attach_function :bru_truncate_bytes, transform + [:int64], :int64
      attach_function :bru_json_escape, transform, :int64
      attach_function :bru_squish, transform, :int64
      attach_function :bru_strip_heredoc, transform, :int64
      attach_function :bru_last_trap_code, [], :int32
    end
    private_constant :Native

    ENCODINGS = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze

    class << self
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

      def squish(word)
        transform(word, :bru_squish)
      end

      def strip_heredoc(word)
        transform(word, :bru_strip_heredoc)
      end

      private

      def plain?(s)
        String === s && s.instance_of?(String) && s.singleton_methods.empty? &&
          s.instance_variables.empty? && ENCODINGS.include?(s.encoding)
      end

      # JRuby has concurrent writers. Compute the length on a private
      # byte snapshot and keep the original object out of the native call.
      def snapshot(s)
        String.new(s) if plain?(s)
      end

      def valid_text?(s)
        s.encoding == Encoding::UTF_8 ? s.valid_encoding? : s.ascii_only?
      end

      def transform(word, operation, a = nil, b = nil)
        s = snapshot(word)
        return unless s
        return if operation == :bru_parameterize && s.encoding == Encoding::BINARY
        case operation
        when :bru_truncate_bytes
          return unless s.encoding == Encoding::UTF_8 && s.valid_encoding?
        when :bru_squish, :bru_truncate_words, :bru_json_escape
          return unless valid_text?(s)
        end
        n = s.bytesize
        capacity = case operation
                   when :bru_underscore, :bru_camelize, :bru_titleize then n * 2
                   when :bru_truncate_words then n + 3
                   when :bru_truncate_bytes then n < a ? n : a
                   when :bru_json_escape then n + 128
                   else n
                   end
        return if capacity > 0x7fff_ffff
        buffer = output_buffer(capacity)
        size = case operation
               when :bru_underscore then Native.bru_underscore(s, n, buffer, capacity)
               when :bru_camelize then Native.bru_camelize(s, n, buffer, capacity, a)
               when :bru_parameterize then Native.bru_parameterize(s, n, buffer, capacity, a, b)
               when :bru_humanize then Native.bru_humanize(s, n, buffer, capacity, a, b)
               when :bru_titleize then Native.bru_titleize(s, n, buffer, capacity, a)
               when :bru_truncate_words then Native.bru_truncate_words(s, n, buffer, capacity, a)
               when :bru_truncate_bytes then Native.bru_truncate_bytes(s, n, buffer, capacity, a)
               when :bru_json_escape then Native.bru_json_escape(s, n, buffer, capacity)
               when :bru_squish then Native.bru_squish(s, n, buffer, capacity)
               when :bru_strip_heredoc then Native.bru_strip_heredoc(s, n, buffer, capacity)
               end
        if operation == :bru_json_escape && size > capacity &&
            size <= 0x7fff_ffff && size <= n * 6 && Native.bru_last_trap_code.zero?
          capacity = size
          previous = buffer
          buffer = output_buffer(capacity)
          previous.free if RUBY_ENGINE == "truffleruby"
          size = Native.bru_json_escape(s, n, buffer, capacity)
        end
        return unless Native.bru_last_trap_code.zero? && size.between?(0, capacity)
        result = buffer.get_bytes(0, size).force_encoding(s.encoding)
        result.freeze if operation == :bru_strip_heredoc && word.frozen?
        result
      ensure
        buffer.free if RUBY_ENGINE == "truffleruby" && buffer
      end

      def output_buffer(capacity)
        size = capacity.zero? ? 1 : capacity
        if RUBY_ENGINE == "truffleruby"
          FFI::MemoryPointer.new(:uint8, size, false)
        else
          FFI::Buffer.new_out(:uint8, size)
        end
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

      def strip_heredoc
        BloodRuby::Inflector.strip_heredoc(self) || super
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
