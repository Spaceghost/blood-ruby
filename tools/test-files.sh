#!/usr/bin/env bash
# Run host-only file operations in two private trees. A low descriptor limit
# catches leaks on exceptional block exits and on GC of unclosed Files.
set -euo pipefail
cd "$(dirname "$0")/.."
br=${BLOOD_RUBY:-"$PWD/bin/blood-ruby"}
cache=${BLOOD_RUBY_CACHE:-"$HOME/.cache/blood-ruby/runtimes"}
if [[ -x "$cache/ruby/bin/ruby" ]]; then export PATH="$cache/ruby/bin:$PATH"; fi
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cat > "$work/files.rb" <<'RUBY'
require "fileutils"
File.binwrite("seed.txt","xyz\x00".b * 17000)
FileUtils.copy_file("seed.txt", "big.txt")
p [FileUtils.compare_file("seed.txt","big.txt"),FileUtils.identical?("seed.txt","big.txt")]
File.open("big.txt","ab"){|out|out.write("x")}
p FileUtils.cmp("seed.txt","big.txt")
File.binwrite("big.txt","xyz\x00".b * 16999 + "xyz!")
p FileUtils.compare_file("seed.txt","big.txt")
require "stringio"
p FileUtils.compare_stream(StringIO.new("abcdef"),StringIO.new("abcdeg"))
FileUtils.rm_f(["seed.txt","big.txt"])
p [File.respond_to?(:utime), File.respond_to?(:lutime), File.utime(1,2), File.utime(nil,nil)]
f = "brutime"
g = "brutime-copy"
l = "brutime-link"
File.write(f, "x")
File.write(g, "y")
begin
  File.symlink(f, l)
  stamp = Time.at(1708967543,987654321,:nanosecond)
  a = Rational(325092173456789123,1000000000)
  p File.utime(a,stamp,l,g)
  stat = File.stat(g)
  p [File.mtime(l).to_i, File.mtime(f).nsec, File.mtime(g) == stamp,File.atime(f).to_r == a, File.atime(g).nsec]
  p File.lutime(1,2,l)
  p [File.lstat(l).atime.to_i, File.lstat(l).mtime.to_i, File.stat(l).mtime == stamp]
  p File.utime(-1.25, Rational(-1, 10), f)
  p [File.atime(f).to_i, File.atime(f).nsec, File.mtime(f).to_i, File.mtime(f).nsec]
  File.open(g) do |io|
    File.rename(g, "moved")
    File.write(g, "new inode")
    File.utime(0, 0, g)
    p [io.atime.to_r == a, io.mtime == stamp, File.atime(io).to_r == a, io.stat.mtime == stamp]
    File.unlink("moved")
    p [io.atime.to_r == a, io.mtime == stamp, io.stat.ino == stat.ino]
  end
  p File.utime(nil, nil, g)
  p [stat.mtime == stamp, File.mtime(g) != stamp]
  [[nil,1],[1,nil],["12",0],[true,1],[Time.now,Time.now,"missing"],[1],[]].each do |args|
    begin p File.utime(*args);rescue => e; p e.class; end
  end
ensure
  File.unlink(l) if File.symlink?(l)
  File.unlink(f, g)
end

base = Dir.pwd
Dir.mkdir("nest")
p Dir.chdir("nest") { |d| [d, Dir.pwd == base + "/nest", File.write("hello", "x")] }
begin
  Dir.chdir("nest") { raise "stop" }
rescue RuntimeError => e
  p [e.message, Dir.pwd == base]
end
p [File.read("nest/hello"), File.chmod(0600, "nest/hello")]
File.open("nest/hello") do |f|
  p [f.stat.mode & 0777, f.chmod(0640), File.stat(f).mode & 0777]
end
mask = File.umask
begin
  previous = File.umask(0077)
  File.write("private", "data")
  p [previous == mask, File.umask, File.stat("private").mode & 0777]
ensure
  File.umask(mask)
end
File.link("nest/hello", "hard")
File.symlink("nest/hello", "soft")
File.write("soft", "after")
p [File.read("hard"), File.symlink?("soft"), File.stat("hard").mode & 0777]
File.symlink("..", "nest/loop")
p Dir["**/*"]
p Dir["nest/loop/nest/*"]
File.open("soft", "r+") do |held|
  File.unlink("nest/hello")
  p [held.stat.size, held.read, File.exist?("soft"), File.symlink?("soft")]
end
def abandon(path)
  File.new(path).read
  nil
end
96.times do
  begin
    File.open("hard") { |f| raise f.read }
  rescue RuntimeError
  end
  abandon("hard")
  GC.start
end
p File.read("hard")

def borrowed_view(file)
  File.new(file.fileno, "r", autoclose: false)
end
File.open("hard") do |f|
  view = borrowed_view(f)
  GC.start
  p [view.read(2), f.read(1), view.tell, view.autoclose?]
  view.close
  p [f.closed?, f.read]
  75.times do
    borrowed_view(f)
    GC.start
  end
  f.rewind
  p f.read
end

[0, 1, 255, 256, 257, 1025, 65537].each do |n|
  data = Random.urandom(n)
  p [data.bytesize, data.encoding == Encoding::BINARY]
end
p Random.urandom(32) != Random.urandom(32)
begin
  Random.urandom(-1)
rescue ArgumentError
  puts "negative size"
end
RUBY
mkdir "$work/ruby" "$work/blood"
(
    ulimit -n 48
    cd "$work/ruby"
    ruby --disable-gems ../files.rb > ../ruby.out
    cd ../blood
    "$br" ../files.rb > ../blood.out
)
diff -u "$work/ruby.out" "$work/blood.out"
cat > "$work/temporary.rb" <<'RUBY'
require "tempfile"
ENV["TMPDIR"] = Dir.pwd
p Tempfile.create(["ruby", ".dat"], binmode: true) { |f|
  p [f.class,f.binmode?,f.stat.mode & 0777,f.path.start_with?(Dir.tmpdir + "/ruby"), File.extname(f.path)]
  f << "test"
  f.rewind
  f.read
}
f = Tempfile.new("sample", ".")
path = f.path
f.write("more")
p [f.size, f.length, File.exist?(path)]
f.close
p [f.closed?, f.size, File.exist?(path)]
f.open
p f.read
f.unlink
p [f.path,f.closed?,File.exist?(path), f.stat.size]
f.close!
p Dir.children(".")

require "tempfile"
ENV["TMPDIR"] = Dir.pwd
path = nil
file = nil
begin
  Tempfile.create do |f|
    path = f.path
    file = f
    f.write("a")
    raise "bad"
  end
rescue => e
  p [e.class, e.message, file.closed?,File.exist?(path)]
end
p Tempfile.create(anonymous: true) { |f| [f.path == Dir.pwd+"/",f.stat.nlink,f.closed?] }
f = Tempfile.open(["tmp",".rb"])
saved = f.path
f.close
p [f.closed?, File.file?(saved), f.open.class]
f.close!
p File.exist?(saved)
p Dir.mktmpdir(["private", ".d"]) { |dir|
  sub = File.join(dir,"more")
  Dir.mkdir(sub)
  File.write(File.join(sub, "file"),"ok")
  [File.stat(dir).mode & 0777, File.directory?(sub)]
}
p Dir.children(".")

require "tempfile"
require "fileutils"
Dir.mktmpdir("suite", Dir.pwd) do |dir|
  a = File.join(dir,"a")
  b = File.join(dir,"b")
  FileUtils.mkdir_p([a,b])
  input = File.join(a,"script")
  File.binwrite(input, "abc\0".b * 18000)
  FileUtils.cp(input,b)
  output = File.join(b,"script")
  p [File.binread(input) == File.binread(output), File.size(output)]
  FileUtils.mv(output, File.join(a,"copy"))
  FileUtils.rm_f(File.join(a,"ghost"))
  p Dir.children(a).sort
  File.symlink(Dir.pwd, File.join(dir,"parent"))
end
p Dir.children(".")

require "tempfile"
ENV["TMPDIR"] = Dir.pwd
def abandon
  file = Tempfile.new("abandoned")
  file.write("x")
  file.close
  file.path
end
file = Tempfile.new("persistent")
file.print "body"
file.close
name = abandon
3.times {GC.start}
p [File.exist?(name),File.exist?(file.path)]
p file.open.read
file.close!
p Dir.children(".")
RUBY
for engine in ruby blood; do
    mkdir "$work/$engine/tmp"
    (
        cd "$work/$engine/tmp"
        if [[ $engine == ruby ]]; then ruby --disable-gems ../../temporary.rb
        else "$br" ../../temporary.rb
        fi
    ) > "$work/$engine.tmp"
    rmdir "$work/$engine/tmp"
done
diff -u "$work/ruby.tmp" "$work/blood.tmp"
# Protect a replacement at the old pathname, even on Ruby versions which
# unlink it unconditionally. Also check finalization of a closed wrapper.
(
    cd "$work/blood"
    mkdir replacement
    cd replacement
    "$br" -rtempfile -e '
      ENV["TMPDIR"] = Dir.pwd
      Tempfile.create do |file|
        name = file.path
        File.rename(name, "original")
        File.write(name, "replacement")
      end
      other = Dir.children(".").find { |name| name != "original" }
      raise unless other && File.read(other) == "replacement"
      temp = Tempfile.new
      temp.close
      File.rename(temp.path, "moved")
      File.write(temp.path, "second")
      temp.close!
      raise unless Dir.children(".").size == 4
      $abandoned = Tempfile.new("on-exit")
      $abandoned.close
    '
    [[ $(find . -type f | wc -l) -eq 4 ]]
)
echo "File operations, GC, temporary files, directories and Random.urandom passed."
