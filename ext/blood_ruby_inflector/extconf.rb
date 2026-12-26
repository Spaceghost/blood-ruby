# frozen_string_literal: true

require_relative "build"

# Source installs on FFI engines link a shared Blood library directly.
# RubyGems passes a private staging directory through sitearchdir.
if RUBY_ENGINE != "ruby"
  require "ffi"
  tuple = "#{FFI::Platform::ARCH}-#{FFI::Platform::OS}"
  file = "libbru.#{FFI::Platform::LIBSUFFIX}"
  if ENV["BLOOD_RUBY_INFLECTOR_LIB"]
    FileUtils.cp(File.join(ENV.fetch("BLOOD_RUBY_INFLECTOR_LIB"), file), ".")
  else
    BloodInflectorBuild.compile(Dir.pwd, shared: file)
  end
  File.write("Makefile", <<~MAKE)
    target = $(sitearchdir)/blood_ruby/native/#{tuple}
    .PHONY: all install clean
    all clean:
    install:
    \tmkdir -p "$(target)"
    \tcp "#{file}" "$(target)/"
  MAKE
  exit
end

require "mkmf"

# A prebuilt archive can be shared between Ruby ABIs on the same target.
# Only the small CRuby bridge is compiled against the local Ruby headers.
prebuilt = ENV["BLOOD_RUBY_INFLECTOR_LIB"]
if prebuilt
  %w[bru.h libbru.a].each { |file| FileUtils.cp(File.join(prebuilt, file), ".") }
else
  BloodInflectorBuild.compile(Dir.pwd)
end

$LOCAL_LIBS << " ./libbru.a -lm -lpthread"
if /linux/ =~ RUBY_PLATFORM
  $LOCAL_LIBS << " -ldl"
  $LDFLAGS << " -Wl,--gc-sections -Wl,--exclude-libs,libbru.a"
end
$distcleanfiles << "bru.h" << "libbru.a"
create_makefile("blood_ruby/inflector_native")
