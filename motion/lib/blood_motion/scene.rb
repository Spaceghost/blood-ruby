# frozen_string_literal: true

module BloodMotion
  # Emit a scene function for the native Blood Motion starter. Coordinates
  # use its 1600 by 900 viewBox. Interpolation runs in Blood on every frame.
  class Scene
    CURVES = {
      linear: "Linear", smooth: "Smoothstep", cubic: "CubicInOut",
      snap: "ExpoOut", settle: "QuartOut", back: "BackOut"
    }.freeze

    attr_reader :name

    def initialize(name, background: "#090909")
      @name = name.to_s.dup.freeze
      raise ArgumentError, "invalid scene name" unless /\A[a-z][a-z0-9_]*\z/.match?(@name)
      @shapes = []
      @values = {}
      @expressions = []
      rect(0, 0, 1600, 900, fill: background)
    end

    # at and to are normalized positions within the shot.
    def tween(from, finish, at: 0, to: 1, ease: :smooth)
      curve = CURVES[ease]
      raise ArgumentError, "unknown easing curve" unless curve
      a = number(at)
      b = number(to)
      unless at >= 0 && to <= 1 && to > at && a != b
        raise ArgumentError, "empty or out-of-range animation window"
      end
      first = number(from)
      last = number(finish)
      ramp = "std.f32.clamp((p - #{a}) / (#{b} - #{a}), 0.0, 1.0)"
      eased = "motion.ease_at(.#{curve}, #{ramp})"
      id = "m#{@expressions.size}"
      @expressions << "    let #{id}: f32 = #{first} + (#{last} - (#{first})) * #{eased}"
      token = Object.new
      @values[token] = "$#{id}"
      token
    end

    def group(x: 0, y: 0, rotate: 0, scale: 1, opacity: 1)
      move = "translate(#{value(x)} #{value(y)}) rotate(#{value(rotate)}) scale(#{value(scale)})"
      @shapes << "<g transform='#{move}' opacity='#{value(opacity)}'>"
      yield self
      @shapes << "</g>"
      self
    end

    def rect(x, y, width, height, fill:, opacity: 1)
      @shapes << "<rect x='#{value(x)}' y='#{value(y)}' width='#{value(width)}' height='#{value(height)}' #{paint(fill, opacity)}/>"
      self
    end

    def circle(x, y, radius, fill:, opacity: 1)
      @shapes << "<circle cx='#{value(x)}' cy='#{value(y)}' r='#{value(radius)}' #{paint(fill, opacity)}/>"
      self
    end

    def line(x1, y1, x2, y2, color:, width: 1, opacity: 1)
      coords = "x1='#{value(x1)}' y1='#{value(y1)}' x2='#{value(x2)}' y2='#{value(y2)}'"
      @shapes << "<line #{coords} stroke='#{rgb(color)}' stroke-width='#{value(width)}' opacity='#{value(opacity)}'/>"
      self
    end

    def path(d, fill:, opacity: 1)
      unless d.is_a?(String) && /\A[Mm][MmLlHhVvCcSsQqTtAaZz0-9eE+, .-]+\z/.match?(d)
        raise ArgumentError, "expected single-line SVG path data"
      end
      @shapes << "<path d='#{d}' #{paint(fill, opacity)}/>"
      self
    end

    def to_blood
      lines = ["fn #{@name}(p: f32) -> str {"]
      lines.concat(@expressions)
      lines << "    \"#{@shapes.join}\""
      lines << "}"
      lines.join("\n") + "\n"
    end

    private

    def number(n)
      unless (n.is_a?(Integer) || n.is_a?(Float)) && n.finite? && n.abs <= 1_000_000
        raise ArgumentError, "expected a finite coordinate"
      end
      units = (n.abs * 100000).round
      sign = n < 0 && units != 0 ? "-" : ""
      "#{sign}#{units / 100000}.#{(100000 + units % 100000).to_s[1, 5]}"
    end

    def value(v)
      @values[v] || number(v)
    end

    def rgb(color)
      unless color.is_a?(String) && /\A#[0-9a-fA-F]{6}\z/.match?(color)
        raise ArgumentError, "expected an RGB hex color"
      end
      color
    end

    def paint(fill, opacity)
      "fill='#{rgb(fill)}' opacity='#{value(opacity)}'"
    end
  end
end
