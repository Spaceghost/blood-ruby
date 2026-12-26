# frozen_string_literal: true

module Bloodshot
  # An interpolation is relative to the start of its shot, in milliseconds.
  class Tween
    attr_reader :from, :to, :start, :duration, :curve

    def initialize(from, to, start, duration, curve)
      @from = from
      @to = to
      @start = start
      @duration = duration
      @curve = curve
    end
  end

  class Shot
    attr_reader :name, :duration, :background, :commands

    def initialize(name, duration, background)
      unless duration.is_a?(Integer) && duration > 0
        raise ArgumentError, "shot duration must be a positive integer in ms"
      end
      @name = name
      @duration = duration
      @background = background
      @commands = []
    end

    def tween(from, to, at: 0, over: nil, ease: :glide)
      over = @duration - at if over.nil?
      Tween.new(from, to, at, over, ease)
    end

    def text(value, x:, y:, size:, face: :regular, color: "#ffffff", opacity: 1, tracking: 0)
      @commands << [:text, value.to_s, x, y, size, face, color, opacity, tracking]
    end

    def rect(x:, y:, w:, h:, color:, opacity: 1, radius: 0)
      @commands << [:rect, x, y, w, h, color, opacity, radius]
    end

    def polygon(points, color:, opacity: 1)
      @commands << [:polygon, points, color, opacity]
    end

    def image(path, x: 0, y: 0, w: 960, h: 540, opacity: 1)
      @commands << [:image, path, x, y, w, h, opacity]
    end

    def video(path, offset: 0, x: 0, y: 0, w: 960, h: 540, opacity: 1)
      @commands << [:video, path, offset, x, y, w, h, opacity]
    end
  end

  # One shot boundary is one editorial cut and one timeline marker.
  class Film
    attr_reader :name, :title, :samples, :fonts, :audio, :shots

    def initialize(name, title: nil, samples: 1, audio: nil)
      unless name.is_a?(String) && /\A[a-z][a-z0-9_]*\z/.match?(name)
        raise ArgumentError, "use a lower-case Blood identifier for the film name"
      end
      unless samples.is_a?(Integer) && samples >= 1 && samples <= 16
        raise ArgumentError, "use 1 to 16 shutter samples"
      end
      @name = name
      @title = title || name
      @samples = samples
      @audio = audio
      @fonts = {}
      @shots = []
    end

    def font(key, path)
      raise ArgumentError, "duplicate face" if @fonts.key?(key)
      raise ArgumentError, "too many fonts" if @fonts.size >= 240
      @fonts[key] = path
    end

    def shot(label, duration, background: "#090909")
      shot = Shot.new(label, duration, background)
      yield shot
      @shots << shot
      shot
    end

    def duration
      @shots.map { |s| s.duration }.sum
    end

    def to_blood
      Compiler.new(self).source
    end
  end
end
