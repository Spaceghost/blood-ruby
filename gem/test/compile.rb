# frozen_string_literal: true

require "bloodshot"

def rejects
  begin
    yield
  rescue ArgumentError
    return
  end
  raise "invalid input was accepted"
end

raise "wrong version" unless /\A\d+\.\d+\.\d+\z/.match?(Bloodshot::VERSION)

film = Bloodshot::Film.new("demo", audio: "target/test.wav")
film.font(:title, "assets/fonts/anton.ttf")
film.shot("First", 1000) do |s|
  x = s.tween(36.25, 75.3, over: 450, at: 120, ease: :out)
  s.text('literal $t "##', face: :title, x: x, y: 40, size: 95)
  s.rect(x: x, y: 205, w: 300, h: 4, color: "#d7193a")
  s.polygon([[10, 12], [12, 10], [10, 10]], color: "#ffffff")
  s.image("target/card.png")
end
film.shot("Last", 1000) do |s|
  s.video("target/test.mp4", offset: 500)
  s.image("target/card.png", opacity: 0.5)
end

src = film.to_blood
raise "nondeterministic" unless src == film.to_blood
raise "timing" unless film.duration == 2000 && src.include?("cuts: [bloodshot.ms(1000)]")
raise "repeated tween" if src.include?("let u1:")
raise "duplicate still" if src.include?("slot: 2u32")
raise "incorrect quoting" unless src.include?('r###"literal $t "##"###')
raise "missing time remap" unless src.include?("t + bloodshot.ms(500)")
raise "bad float" unless src.include?("75.3000")
rejects { Bloodshot::Film.new("bad.name") }
rejects { Bloodshot::Film.new("empty").to_blood }
rejects { film.font(:title, "duplicate.ttf") }
rejects { film.shot("Zero", 0) {} }
rejects do
  invalid = Bloodshot::Film.new("demo")
  invalid.shot("Input", 100) { |s| s.text("Text", x: "v.exit()", y: 10, size: 15) }
  invalid.to_blood
end
rejects do
  invalid = Bloodshot::Film.new("demo")
  invalid.shot("Input", 100) { |s| s.rect(x: 0, y: 0, w: 5, h: 1, color: "#ff0000\n") }
  invalid.to_blood
end
puts src
