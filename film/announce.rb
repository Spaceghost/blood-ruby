# frozen_string_literal: true

# Both gems are installed through the runtime's normal package manager.
# Use the measured inputs for titles, bar lengths, the storyboard and captions.
require "blood_motion"
require "bloodshot"

def report(name)
  JSON.parse(File.read("results/#{name}.json"))
end

def number(n, places = 2)
  factor = 10**places
  v = (n * factor).round
  decimals = (factor + v % factor).to_s[1, places]
  "#{v / factor}.#{decimals}"
end

def thousands(n)
  return n.to_s if n < 1000
  "#{thousands(n / 1000)},#{(1000 + n % 1000).to_s[1, 3]}"
end

def timing(data, program)
  rows = []
  %w[blood-ruby cruby mruby zRuby].each do |engine|
    values = data["samples"][program][engine.downcase]["wall_ms"].sort
    mid = values.size / 2
    med = (values[mid] + values[(values.size - 1) / 2]) / 2.0
    label = { "cruby" => "CRuby", "zRuby" => "ZRuby" }[engine] || engine
    rows << [label, med / data["repeat"]]
  end
  rows
end

class Titles
  PAPER = "#fff0d4"
  INK = "#ff2332"
  RED = "#c80c22"
  MUTED = "#dcbdad"
  DARK = "#0b0607"

  def initialize(layer, entry)
    @s = layer
    @duration = entry.duration_ms
    if entry.scene == "registers"
      @s.video("target/registers.mp4")
    else
      @s.video("target/garnet.mp4", offset: entry.start_ms)
    end
  end

  def tween(a, b, at, over, curve = :glide)
    @s.tween(a, b, at: at, over: over, ease: curve)
  end

  def reveal(at, length = 120)
    tween(0, 1, at, length, :out)
  end

  def type(value, x, y, size, at = 0, face = :mono, color = PAPER, lift = 10)
    top = lift == 0 ? y : tween(y + lift, y, at, 405, :snap)
    @s.text(value, face: face, x: x, y: top, size: size, color: color,
            opacity: reveal(at))
  end

  def rule(x, y, w, h, color, at = 0, duration = 470)
    @s.rect(x: x, y: y, w: tween(0.1, w, at, duration, :glide), h: h, color: color)
  end

  def guide(text, index)
    type(text, 48, 34, 14, 70, :mono, PAPER, 0)
    type(index, 848, 34, 14, 110, :mono, INK, 0)
    rule(48, 66, 864, 1.4, RED, 0)
  end

  def cross(x, y, delay)
    rule(x - 9, y, 19, 1.3, PAPER, delay, 175)
    @s.rect(x: x, y: y - 9, w: 1.3, h: 19, color: PAPER, opacity: reveal(delay))
  end

  def prologue
    cross(46, 47, 80)
    cross(914, 47, 240)
    cross(46, 493, 110)
    cross(914, 493, 50)
    type("SPACEGHOST", 319, 210, 70, 115, :display, PAPER, 22)
    type("P R E S E N T S", 399, 310, 18, 410, :mono, PAPER, 0)
  end

  def title(version, final)
    cross(46, 47, 70)
    cross(914, 47, 105)
    cross(46, 493, 90)
    cross(914, 493, 125)
    if final
      type("BLOOD", 62, 52, 159, 110, :display, PAPER, 52)
      type("-RUBY", 61, 202, 171, 235, :display, INK, 42)
      type("spacegho.st/blood-ruby", 66, 412, 29, 528, :mono, PAPER, 12)
      type("MADE WITH BLOOD MOTION + BLOODSHOT FOR RUBY", 66, 484, 12, 820, :mono, MUTED, 4)
    else
      # Stagger the two baselines to land with the second drum attack.
      type("BLOOD", 62, 54, 164, 110, :display, PAPER, 68)
      type("-RUBY", 59, 211, 174, 253, :display, INK, 58)
      type("A Ruby interpreter written in Blood.", 67, 425, 18, 610, :mono, PAPER, 15)
      type("V#{version}    /    EXPERIMENTAL", 67, 486, 12, 840, :mono, MUTED, 4)
    end
  end

  def bytecode
    type("RUBY SOURCE", 75, 72, 15, 100, :mono, MUTED, 6)
    type("puts 6 * 7", 73, 113, 45, 210, :mono, PAPER, 18)
    %w[Int Mul Call].each_with_index do |op, i|
      at = 485 + 352 * i
      y = 201 + 54 * i
      type("0#{i}", 77, y + 5, 16, at, :mono, INK)
      type("Op.#{op}", 128, y, 24, at, :mono, PAPER)
      type(["6", "7", "puts"][i], 280, y, 24, at + 30, :mono, MUTED)
    end
    type("42", 622, 151, 191, 2200, :display, PAPER, 50)
    type("REGISTER BYTECODE", 76, 399, 16, 1020, :mono, INK, 8)
    type("Linux  /  WebAssembly", 76, 431, 21, 2110, :mono, PAPER)
  end

  def comparison(rows, first, runs, repeat)
    guide("RUNTIME     /     MEDIAN WALL TIME     /     LOWER IS FASTER", first ? "01 / 04" : "02 / 04")
    type(first ? "FRESH START" : "FIBONACCI", 45, 73, 84, 80, :display, PAPER, 26)
    info = first ? "puts 42  /  new process" : "fib(30)   /   #{repeat} per process"
    type(info, 552, 113, 18, 215, :mono, PAPER)
    type("#{runs} trials   /   ms per run", 552, 141, 15, 260, :mono, MUTED)
    longest = rows.map { |r| r[1] }.max
    rows.each_with_index do |row, i|
      name = row[0]
      value = row[1]
      y = 208 + i * 61
      at = 350 + i * 145
      color = i == 0 ? INK : PAPER
      type(name, 48, y, 23, at, :mono, color, 12)
      rule(234, y + 13, 478, 1, "#604344", 150)
      rule(234, y + 3, 478 * value / longest, 21, color, at, 965)
      type(number(value, 3), 756, y - 4, 27, at + 328, :mono, color, 7)
    end
    type("BLOOD-RUBY   /   CRUBY   /   MRUBY   /   ZRUBY", 48, 486, 13, 970, :mono, MUTED, 0)
    type("i7-9700K  +  LINUX", 754, 486, 13, 1020, :mono, MUTED, 0)
  end

  def partial
    @s.rect(x: 0, y: 0, w: 960, h: 540, color: DARK, opacity: tween(0, 0.25, 80, 330))
    type("KEEP RUBY.", 52, 93, 116, 311, :display, PAPER, 41)
    type("SWAP ONE", 52, 211, 93, 1490, :display, PAPER, 41)
    type("METHOD.", 52, 304, 93, 1825, :display, INK, 40)
    type("blood-ruby-activesupport", 56, 453, 19, 2140, :mono, PAPER)
  end

  def active(replay, samples)
    guide("ACTIVESUPPORT     /     REDMINE CALL REPLAY     /     CRUBY", "03 / 04")
    type("ACTIVESUPPORT", 46, 75, 75, 106, :display, PAPER, 25)
    type("Stock time / adapter time", 582, 126, 19, 280, :mono, MUTED)
    methods = ["underscore", "camelize", "blank?", "xml_name_escape"]
    largest = methods.map { |name| replay[name]["speedup"] }.max
    methods.each_with_index do |name, i|
      data = replay[name]
      y = 202 + 61 * i
      at = 414 + 142 * i
      type(name, 48, y, 23, at, :mono, PAPER, 8)
      rule(303, y + 4, 445 * data["speedup"] / largest, 22, INK, at, 805)
      type(number(data["speedup"]) + "x", 789, y - 9, 37, at + 247, :display, PAPER, 13)
    end
    type("METHOD TIMINGS   /   #{samples} SAMPLES EACH   /   MATCHING OUTPUTS", 48, 482, 14, 1170, :mono, MUTED)
  end
  def redmine(rails)
    check = rails["tests"]["adapter"]
    req = rails["summary"]["requests"]
    guide("REDMINE     /     RAILS + SQLITE     /     CRUBY + BLOOD", "04 / 04")
    type(thousands(check["tests"]), 42, 75, 212, 113, :display, PAPER, 55)
    type("TESTS", 51, 308, 68, 456, :display, INK, 22)
    type("#{check['failures']} FAILURES", 525, 127, 49, 575, :display, PAPER, 15)
    type("#{check['errors']} ERRORS", 525, 186, 49, 712, :display, PAPER, 15)
    type("#{check['skipped'].size} SKIPPED", 525, 245, 49, 851, :display, MUTED, 15)
    rule(51, 427, 858, 2, RED, 1101)
    a = number(req["stock"]["six_pages_ms"])
    b = number(req["adapter"]["six_pages_ms"])
    type("6 PAGES    /    STOCK #{a} ms    /    WITH ADAPTER #{b} ms", 52, 459, 21, 1280, :mono, PAPER)
  end

  def coverage(passed, total)
    guide("BLOOD-RUBY     /     SELECTED CRUBY BOOTSTRAP CHECKS", "VM")
    type(passed, 114, 83, 201, 222, :display, PAPER, 42)
    type("/", 451, 121, 136, 484, :display, INK, 16)
    type(total, 528, 83, 201, 613, :display, PAPER, 42)
    rule(49, 346, 860, 6, RED, 375, 1041)
    rule(49, 346, 860 * passed.to_f / total, 6, PAPER, 430, 1370)
    type("PASSING", 51, 375, 43, 960, :display, PAPER)
    type("#{total - passed} STILL OPEN", 580, 375, 43, 1290, :display, INK)
    type("EXPERIMENTAL    /    FULL RAILS BOOT IS A WORK IN PROGRESS", 49, 482, 14, 1710, :mono, MUTED)
  end
end

single = report("single")
batch = report("batch")
rails = report("redmine")
bootstrap = report("bootstrap")
sha = single["executables_sha256"]["blood-ruby"]
unless sha == batch["executables_sha256"]["blood-ruby"] && sha == rails["sha256"] &&
       sha == bootstrap["executables_sha256"]["blood-ruby"]
  raise "mixed blood-ruby builds"
end
version = single["versions"]["blood-ruby"].split(" ")[1]
first = timing(single, "startup")
fib = timing(batch, "fibonacci")
passed = bootstrap["totals"]["blood-ruby"]["pass"]
total = bootstrap["totals"]["cruby"]["pass"]
replay = rails["summary"]["replay"]
tests = rails["tests"]["adapter"]
pages = rails["summary"]["requests"]
page_change = pages["adapter"]["six_pages_ms"] < pages["stock"]["six_pages_ms"] ? "Lower six-page median." : "No overall page speedup."
story = BloodMotion::Story.new
story.shot(:opening, seconds: 2, line: "Spaceghost presents")
story.shot(:drop, seconds: 2, line: "A drop separates from a cut ruby.")
story.shot(:poster, seconds: 4, line: "blood-ruby #{version}. A Ruby interpreter written in Blood.")
story.shot(:registers, seconds: 4, line: "Ruby source becomes register bytecode. Six times seven prints 42.")
story.shot(:startup, seconds: 4, line: "Start, print 42 and exit. blood-ruby takes #{number(first[0][1], 3)} milliseconds.")
story.shot(:fib, seconds: 4, line: "Fibonacci, 30. CRuby takes #{number(fib[1][1])} milliseconds. blood-ruby takes #{number(fib[0][1])}.")
story.shot(:partial, seconds: 4, line: "Keep Ruby. Swap one method with the blood-ruby-activesupport gem.")
story.shot(:replay, seconds: 4, line: "Replaying Redmine calls, underscore is #{number(replay['underscore']['speedup'])} times faster.")
story.shot(:pages, seconds: 4, line: "CRuby with the adapter. #{thousands(tests['tests'])} tests, #{tests['skipped'].size} skipped. #{page_change}")
story.shot(:coverage, seconds: 4, line: "The experimental VM passes #{passed} of #{total} selected CRuby checks.")
story.shot(:close, seconds: 4, line: "Try the interpreter at spacegho.st/blood-ruby.")
if ARGV.first == "--story"
  puts story.json
  exit
elsif ARGV.first == "--vtt"
  puts story.webvtt.rstrip
  exit
end

film = Bloodshot::Film.new("blood_ruby", title: "blood-ruby", samples: 1, audio: "target/contact.wav")
film.font(:display, "assets/fonts/anton.ttf")
film.font(:mono, "assets/fonts/ibm-plex-mono-400.ttf")
story.compose(film) do |entry, layer|
  cut = Titles.new(layer, entry)
  case entry.scene
  when "opening" then cut.prologue
  when "poster" then cut.title(version, false)
  when "registers" then cut.bytecode
  when "startup" then cut.comparison(first, true, single["runs"], single["repeat"])
  when "fib" then cut.comparison(fib, false, batch["runs"], batch["repeat"])
  when "partial" then cut.partial
  when "replay" then cut.active(replay, rails["samples"]["replay"]["stock"]["underscore"]["ns"].size)
  when "pages" then cut.redmine(rails)
  when "coverage" then cut.coverage(passed, total)
  when "close" then cut.title(version, true)
  end
end
raise "wrong score length" unless film.duration == 40000
# Pin these scene customizations to the 0.1.1 compiler. Video images are
# drawn over base UI panels. Put our ink in a separate foreground layer.
source = film.to_blood.sub("pub struct Reel {", File.read("film/typeset.blood.in") + "\n@derive(Copy)\npub struct Reel {")
source = source.gsub("stage.type_line(mut v,", "caption(mut stage, mut v,")
source = source.gsub("540.0), 1.0)\n", "540.0), 1.0)\n                stage.layer_begin(v, bloodshot.gpu.LayerTransform.identity())\n")
raise "missing ink layer" unless source.include?("stage.layer_begin")
puts source
