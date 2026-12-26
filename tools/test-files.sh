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
echo "Directory, modes, links, descriptor lifetime, GC and Random.urandom match CRuby."
