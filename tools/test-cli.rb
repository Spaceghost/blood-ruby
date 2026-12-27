#!/usr/bin/env ruby
# frozen_string_literal: true

# Exercise the native option parser, ARGF and the compiled input loop.
require "open3"
require "rbconfig"
require "tmpdir"

engine = File.expand_path(ARGV.fetch(0, "bin/blood-ruby"))
abort "build blood-ruby first" unless File.executable?(engine)

cases = []
Dir.mktmpdir("blood-cli-") do |dir|
  Dir.mkdir("#{dir}/lib")
  File.write("#{dir}/lib/one.rb", 'puts "one"; MESSAGE = "ok"')
  File.write("#{dir}/lib/two.rb", 'puts MESSAGE')
  File.write("#{dir}/switch.rb", 'p [$opt, $_long_flag, ARGV]')
  File.write("#{dir}/first", "a:1\nb:2\n")
  File.write("#{dir}/second", "c:3\n")
  File.write("#{dir}/script", 'p ARGV')
  File.chmod(0o755, "#{dir}/script")
  File.write("#{dir}/hybrid", "#!/bin/sh\nexit 42\n#!/usr/bin/env ruby\np __LINE__\n")
  File.write("#{dir}/wrapped", "not a program\n#!/usr/bin/env ruby\np __LINE__\n")
  File.write("#{dir}/lib/env.rb", "puts :environment")

  flags = 'p [$VERBOSE, $-v, $-w, $-W, $DEBUG, $-d, $-p, $-a, $-l]'
  encodings = 'p [Encoding.default_external.name, Encoding.default_internal&.name, __ENCODING__.name]'
  [[], %w[-w], %w[-d], %w[--debug], %w[-W0], %w[-W1], %w[-W2], %w[-dW0]].each do |options|
    cases << [[*options, "-e", flags]]
  end
  cases.concat([
    [["-n", "-e", 'BEGIN { puts :start }; next if $. == 2; p [__LINE__, $., $_]; END { puts :end }'], "a\nb\nc\n"],
    [["-p", "-e", '$_ = $_.upcase'], "red\nblue\n"],
    [["-pl", "-e", '$_ = ($.).to_s + ":" + $_'], "a\nb"],
    [["-an", "-e", 'p [$F, $-a]'], "first second\nlast\n"],
    [["-naF:", "-e", 'p [$F, $.]', "first", "second"]],
    [["-ne", 'print if $. == 1'], "abc\ndef\n"],
    [["-ln", "-e", 'BEGIN { $/ = "end" }; p [$_, $-l, $\]'], "abcenddefend"],
    [["-072", "-n", "-e", 'p [$_, $/, $-0]'], "1:2:3"],
    [["-0", "-n", "-e", 'p $_.bytes'], "abc\0def\0"],
    [["-0777", "-n", "-e", 'p [$_,$/]'], "x\ny\n"],
    [["-00", "-n", "-e", 'p [$_,$/]'], "abc\n\ndef\n"],
    [["-e", '$, = ":"; $\ = "!"; print 1, 2, 3']],
    [["-s", "switch.rb", "-opt", "--long-flag=abc", "tail", "-unparsed"]],
    [["-se", 'p [$opt, $_long_flag, ARGV]', "--", "-opt=yes", "--long-flag", "--", "-a"]],
    [["-Ilib", "-rone", "-r", "two", "-e", 'p $LOAD_PATH.first == File.expand_path("lib")']],
    [["-C", "lib", "-e", 'p [File.basename(Dir.pwd), File.file?("one.rb")]']],
    [["-S", "script", "--argument"]],
    [["--enable-frozen-string-literal", "-e", 'p "fixed".frozen?']],
    [["--enable-frozen-string-literal", "-e", "# frozen_string_literal: false\np 'mutable'.frozen?"]],
    [["-E", "euc-jp:shift_jis", "-e", encodings]],
    [["--external-encoding=iso-8859-1", "--internal-encoding=UTF-8", "-e", encodings]],
    [["-U", "-e", encodings]],
    [["--disable-gems", "-e", "p defined?(Gem)"]],
    [["--enable=gems", "-e", "p defined?(Gem)"]],
    [["-x", "wrapped"]],
    [["hybrid"]],
    [["-w", "-W:no-deprecated", "-e", 'p [Warning[:deprecated], Warning[:experimental]]']],
    [["-W:deprecated", "-W:no-experimental", "-e", 'p [Warning[:deprecated], Warning[:experimental]]']],
    [["-e", flags], "", "-W0"],
    [["-W1", "-e", flags], "", "-W2"],
    [["-Ilib", "-rone", "-e", "puts :main"], "", "-renv"],
    [["-e", 'puts File.basename($LOAD_PATH.first)'], "", "-Ilib"],
    [["--disable=rubyopt", "-e", flags], "", "-W2"],
    [["-EUTF-8:ISO-8859-1", "-e", encodings], "", "-U"]
  ])

  Dir.mkdir("#{dir}/other")
  File.symlink("lib", "#{dir}/alias")
  File.write("#{dir}/lib/selected.rb", 'puts :first')
  File.write("#{dir}/other/selected.rb", 'puts :second')
  cases << [["-e", <<~'RUBY']]
    $LOAD_PATH.replace(%w[missing alias])
    p require("selected")
    p File.basename(File.dirname($LOADED_FEATURES.last))
    $LOAD_PATH.unshift("other")
    p require("selected.rb")
    $LOADED_FEATURES.delete_if { |s| s.end_with?("/selected.rb") }
    GC.start
    p require("selected")
    p load("selected.rb")
    $LOAD_PATH.replace([File.expand_path("lib")])
    p require("selected")
  RUBY

  failed = 0
  cases.each do |args, input, options|
    env = { "PATH" => "#{dir}:/usr/bin:/bin", "HOME" => dir, "LANG" => "C.UTF-8" }
    env["RUBYOPT"] = options if options
    results = [RbConfig.ruby, engine].map do |ruby|
      out, err, status = Open3.capture3(env, "timeout", "--kill-after=2s", "8s", ruby, *args, chdir: dir,
                                       stdin_data: input.to_s.b, binmode: true, unsetenv_others: true)
      status.success? ? out : [status.exitstatus, err[0, 300]]
    end
    next if results.first.is_a?(String) && results.uniq.size == 1
    warn "#{args.inspect}\nCRuby #{results.first.inspect}\nBlood Ruby #{results.last.inspect}"
    failed += 1
  end
  abort "#{failed} comparisons failed" unless failed.zero?

  output, err, status = Open3.capture3({ "RUBYOPT" => "-eputs(123)" }, engine, "-e", "puts 42",
                                      chdir: dir, unsetenv_others: true)
  abort "accepted script injection through RUBYOPT" unless output.empty? && err.include?("RuntimeError") && status.exitstatus == 1
end
puts "#{cases.size} native command-line comparisons passed"
