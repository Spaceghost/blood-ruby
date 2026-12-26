# frozen_string_literal: true

# Release builds use the same Blood archive as the source gem. Compile a
# small CRuby bridge once per supported Ruby ABI, plus one FFI library.
require "fileutils"
require "rubygems/package"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
DEST = "#{ROOT}/pkg/components"
ARCHIVE = "#{DEST}/libbru.a"
OUTPUT = "lib/blood_ruby/native"
# Official Ruby bookworm images, pinned to the Linux x86-64 manifests.
IMAGES = {
  "3.1" => "78004237c5b503d0b5f5a9af7d6a1afff39163d316bf02b84d7f9022a0470812",
  "3.2" => "26aedfecb55c62fcac0af6329960e4bfeb8417376581ab14d8e78c2ac3076499",
  "3.3" => "1a4b097a33bc478968b6a47ae59f4111c0d1b79102089b581e096bb2efc7d01a",
  "3.4" => "7ee644f4110175f6cf5da2e0ec1c3187926d000cda906a841d6abf4e70e944a6",
  "4.0" => "774cef3ba22213d22e7824441184e6d1a4fc2b1106c0cb35bfc3ed776796e283"
}.freeze
ABIS = (IMAGES.keys + ["4.1"]).freeze
ZIG = [ENV.fetch("ZIG", "zig"), "cc", "-target", "x86_64-linux-gnu.2.31", "-shared",
       "-Wl,--gc-sections", "-Wl,-z,relro,-z,now", "-s"].freeze

def bridge(abi, work, map)
  dir = "#{work}/#{OUTPUT}/#{abi}.0"
  FileUtils.mkdir_p(dir)
  src = "ext/blood_ruby_inflector/inflector_native.c"
  obj = "#{work}/bridge-#{abi}.o"
  args = %w[-fPIC -fvisibility=hidden -O3 -fno-strict-aliasing -fstack-protector-strong]
  if abi == "4.1"
    abort "Use CRuby 4.1 for the platform build" unless RUBY_ENGINE == "ruby" && RbConfig::CONFIG["ruby_version"] == "4.1.0"
    headers = RbConfig::CONFIG.values_at("rubyhdrdir", "rubyarchhdrdir")
    system("cc", *args, *headers.map { |p| "-I#{p}" }, "-I#{DEST}", "-c", src, "-o", obj, exception: true)
  else
    # The header compile needs no network, access to the working tree
    # outside the bridge, executable from the project, or writeable bind.
    script = <<~'SH'
      test "$(ruby -rrbconfig -e 'print RbConfig::CONFIG.fetch("ruby_version")')" = "$0.0"
      cc "$@" -I"$(ruby -rrbconfig -e 'print RbConfig::CONFIG.fetch("rubyhdrdir")')" \
        -I"$(ruby -rrbconfig -e 'print RbConfig::CONFIG.fetch("rubyarchhdrdir")')" \
        -I/tmp -c /tmp/bridge.c -o /tmp/bridge.o
      cat /tmp/bridge.o
    SH
    system("podman", "run", "--rm", "--network=none", "--cap-drop=all", "--security-opt=label=disable",
           "--security-opt=no-new-privileges", "-v", "#{ROOT}/#{src}:/tmp/bridge.c:ro",
           "-v", "#{DEST}/bru.h:/tmp/bru.h:ro", "docker.io/library/ruby@sha256:#{IMAGES.fetch(abi)}",
           "sh", "-ec", script, abi, *args, out: obj, exception: true)
  end
  system(*ZIG, "-Wl,--version-script=#{map}", "-o", "#{dir}/inflector_native.so", obj, ARCHIVE,
         "-ldl", "-lm", "-lpthread", exception: true)
end

def package(platform, work, binaries)
  spec = Gem::Specification.load("#{ROOT}/blood-ruby-inflector.gemspec").dup
  files = spec.files.select { |path| path.start_with?("lib/", "notices/") }
  files.each do |path|
    FileUtils.mkdir_p(File.dirname("#{work}/#{path}"))
    FileUtils.cp(path, "#{work}/#{path}")
  end
  spec.platform = Gem::Platform.new(platform)
  spec.required_ruby_version = [">= 3.1", "< 4.2.dev"] unless platform == "java"
  spec.extensions = []
  spec.files = files + binaries
  spec.description = "Packaged blood-ruby naming and text functions for #{platform} on Linux x86-64 (glibc)."
  Dir.chdir(work) { Gem::Package.build(spec, false, false, "#{DEST}/#{spec.file_name}") }
end

Dir.chdir(ROOT)
abort "Linux x86-64 required" unless RUBY_PLATFORM.start_with?("x86_64-linux")
Dir.mktmpdir("blood-components-") do |work|
  map = "#{work}/bridge.map"
  File.write(map, "{ global: Init_inflector_native; local: *; };\n")
  ABIS.each { |abi| bridge(abi, work, map) }
  library = "#{OUTPUT}/x86_64-linux/libbru.so"
  FileUtils.mkdir_p(File.dirname("#{work}/#{library}"))
  system(*ZIG, "-Wl,--whole-archive", ARCHIVE, "-Wl,--no-whole-archive", "-Wl,-z,defs",
         "-o", "#{work}/#{library}", "-ldl", "-lm", "-lpthread", exception: true)
  bridges = ABIS.map { |abi| "#{OUTPUT}/#{abi}.0/inflector_native.so" }
  package("x86_64-linux-gnu", work, bridges)
  package("java", work, [library])
end
