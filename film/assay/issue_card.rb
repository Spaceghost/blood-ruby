# frozen_string_literal: true

require "blood_motion"
require "bloodshot"

# The same file feeds the public ActiveSupport benchmark explorer. The
# ratios are within each host Ruby. This is not a full Rails request.
def number(n)
  fixed = (n * 100).round
  "#{fixed / 100}.#{(100 + fixed % 100).to_s[1, 2]}"
end

class IssueCard
  PAPER = "#fff1d5"
  INK = "#ff1428"
  MUTED = "#e7cdb4"
  BASE = "#55111b"

  def initialize(layer, entry, rows, version)
    @s = layer
    @s.video("target/crimson.mp4", offset: entry.start_ms)
    @rows = rows
    @stock = number(rows[0]["stock_ns"] / 1000.0)
    @fast = number(rows[0]["adapter_ns"] / 1000.0)
    text("blood-ruby", 89, 29, 31, PAPER, :display)
    text("v#{version}", 243, 43, 15, MUTED)
  end

  def text(copy, x, y, size, color = PAPER, face = :mono, at = nil, from = 13)
    alpha = 1
    if at
      alpha = @s.tween(0, 1, at: at, over: 135, ease: :out)
      y = @s.tween(y + from, y, at: at, over: 365, ease: :snap)
    end
    @s.text(copy, face: face, x: x, y: y, size: size, color: color, opacity: alpha)
  end

  def rule(x, y, width, height, color, at = nil)
    w = at ? @s.tween(0.1, width, at: at, over: 460, ease: :glide) : width
    @s.rect(x: x, y: y, w: w, h: height, color: color)
  end

  def poster
    # A complete cover from frame zero, without a fade or title build.
    text("ACTIVESUPPORT", 39, 72, 69, INK, :display)
    text(number(@rows[0]["speedup"]), 39, 128, 174, PAPER, :display)
    text("×", 368, 103, 174, PAPER, :display)
    text("CRUBY SPEEDUP", 40, 311, 65, PAPER, :display)
    text("Issue card  /  5 string calls", 41, 397, 21)
    text("spacegho.st/blood-ruby", 42, 452, 19, MUTED)
    text("Stock #{@stock} µs  →  Blood #{@fast} µs", 519, 452, 19)
  end

  def recipe
    text("ONE ISSUE CARD.", 40, 83, 57, PAPER, :display, 0)
    text("FIVE STRING CALLS.", 40, 147, 49, INK, :display, 150)
    words = %w[parameterize truncate_words humanize camelize titleize]
    words.each_with_index do |word, index|
      at = 380 + index * 275
      y = 223 + index * 43
      rule(43, y + 12, 15, 5, INK, at)
      text(".#{word}", 75, y, 24, PAPER, :mono, at, 9)
    end
    text("CRuby  /  #{@stock} → #{@fast} µs", 42, 453, 19, MUTED, :mono, 1810)
  end

  def engines
    text("ISSUE CARD", 39, 78, 65, INK, :display, 0)
    text("Stock time / adapter time", 42, 165, 20, PAPER, :mono, 75)
    max = @rows.map { |row| row["speedup"] }.max
    %w[CRuby JRuby TruffleRuby].each_with_index do |label, index|
      y = 213 + index * 79
      ratio = @rows[index]["speedup"]
      at = 155 + index * 240
      text(label, 42, y, 26, PAPER, :mono, at)
      text("#{number(ratio)}×", 343, y - 15, 43, PAPER, :display, at + 295)
      rule(42, y + 44, 413, 8, BASE)
      rule(42, y + 44, 413 * ratio / max, 8, INK, at)
    end
    text("Same 5 calls on each Ruby", 42, 451, 20, MUTED, :mono, 1120)
  end

  def close(count, rails)
    text("3 RUBIES.", 38, 81, 106, PAPER, :display, 0, 27)
    text("#{count} WORKLOADS.", 40, 213, 68, INK, :display, 190)
    text("ActiveSupport #{rails}", 42, 325, 22, PAPER, :mono, 490)
    rule(43, 376, 78, 5, INK, 613)
    text("spacegho.st/blood-ruby", 42, 399, 24, PAPER, :mono, 712)
    text("#activesupport", 42, 438, 24, INK, :mono, 838)
  end
end

def build_scene
  data = JSON.parse(File.read("results/components.json"))
  host = data["ruby"]
  count = host["summary"].size
  rails = host["active_support"]
  version = host["gems"].keys.find { |file| file.start_with?("blood-ruby-activesupport-") }
  version = version.delete_prefix("blood-ruby-activesupport-").delete_suffix(".gem")
  rows = []
  %w[ruby jruby truffleruby].each do |engine|
    run = data[engine]
    row = run["summary"]["issue_card"]
    raise "unexpected ActiveSupport version" unless run["active_support"] == rails
    raise "mixed releases" unless run["gems"]["blood-ruby-activesupport-#{version}.gem"]
    raise "different workloads" unless run["summary"].size == count && row["enabled"]
    if rows.size > 0
      %w[inputs_sha256 outputs_sha256].each do |key|
        raise "different #{key}" unless rows[0][key] == row[key]
      end
    end
    ratio = row["stock_ns"] / row["adapter_ns"]
    raise "incorrect speedup" unless (ratio - row["speedup"]).abs < 0.00001
    rows << row
  end
  ratio = rows.map { |row| number(row["speedup"]) }
  story = BloodMotion::Story.new
  story.shot(:poster, seconds: 4, line: "The blood-ruby adapter ran five ActiveSupport calls #{ratio[0]} times as fast on CRuby.")
  story.shot(:recipe, seconds: 4, line: "Build a slug, shorten a title, label a field and format a model name.")
  story.shot(:engines, seconds: 4, line: "Issue card speedups: CRuby #{ratio[0]}×, JRuby #{ratio[1]}× and TruffleRuby #{ratio[2]}×.")
  story.shot(:results, seconds: 4, line: "Compare all #{count} workloads at spacegho.st/blood-ruby#activesupport.")
  return story.json if ARGV.first == "--story"
  return story.webvtt.rstrip if ARGV.first == "--vtt"
  film = Bloodshot::Film.new("issue_card", title: "ActiveSupport / blood-ruby", samples: 1, audio: "target/carmine.wav")
  film.font(:display, "assets/fonts/anton.ttf")
  film.font(:mono, "assets/fonts/ibm-plex-mono-400.ttf")
  story.compose(film) do |entry, layer|
    cut = IssueCard.new(layer, entry, rows, version)
    case entry.scene
    when "poster" then cut.poster
    when "recipe" then cut.recipe
    when "engines" then cut.engines
    when "results" then cut.close(count, rails)
    end
  end

  # Put the UI pass above the offline plate. See film/announce.rb.
  source = film.to_blood
  helper = File.read("film/typeset.blood.in")
  source = source.gsub("pub struct Reel {", helper + "\npub struct Reel {")
  source = source.gsub("stage.type_line(mut v,", "caption(mut stage, mut v,")
  source = source.gsub("540.0), 1.0)\n", "540.0), 1.0)\n                stage.layer_begin(v, bloodshot.gpu.LayerTransform.identity())\n")
  raise "missing ink layer" unless source.include?("stage.layer_begin")
  source
end

puts build_scene
