# frozen_string_literal: true

require "bloodshot"

film = Bloodshot::Film.new("contact", title: "First contact", samples: 4)
film.font(:poster, "assets/fonts/anton.ttf")

film.shot("Strike", 1500) do |s|
  x = s.tween(42, 634, over: 800, ease: :whip)
  s.rect(x: 44, y: 394, w: 872, h: 2, color: "#db203b")
  s.polygon([[x, 136], [914, 136], [774, 370]], color: "#db203b")
  s.text("BLOOD", face: :poster, x: 42, y: 54, size: 218)
end

film.shot("Answer", 1500, background: "#db203b") do |s|
  y = s.tween(150, 128, over: 360)
  s.text("RUBY", face: :poster, x: 42, y: y, size: 190, color: "#090909")
end

puts film.to_blood
