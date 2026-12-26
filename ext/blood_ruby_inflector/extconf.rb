# frozen_string_literal: true

require "mkmf"
require_relative "build"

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
