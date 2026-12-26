# frozen_string_literal: true

module BloodMotion
  # All boundaries live on the same 30 Hz grid as Blood Motion's timeline.
  # Round absolute boundaries once so adjacent durations never accumulate drift.
  class Shot
    attr_reader :scene, :start_frame, :end_frame, :line, :wav

    def initialize(row, start_frame)
      @row = row.freeze
      @scene = row["scene"]
      @line = row["line"]
      @wav = row["wav"]
      @start_frame = start_frame
      @end_frame = start_frame + (row["seconds"] * 30).ceil
      freeze
    end

    def start_ms
      (@start_frame * 1000 + 15) / 30
    end

    def end_ms
      (@end_frame * 1000 + 15) / 30
    end

    def duration_ms
      end_ms - start_ms
    end

    def to_h
      @row.dup
    end
  end

  class Story
    JOINS = %w[cut page gear clock joint yarn].freeze
    SOUNDS = %w[none sweep chime page sparkle pop].freeze
    FIELDS = %w[scene seconds line join sound wav].freeze

    def self.parse(source)
      rows = JSON.parse(source)
      unless rows.is_a?(Array) && !rows.empty?
        raise ArgumentError, "expected a nonempty array of shots"
      end
      story = new
      rows.each do |row|
        unless row.is_a?(Hash) && row.keys.all? { |key| FIELDS.include?(key) }
          raise ArgumentError, "invalid shot or unknown field"
        end
        if row.values.include?(nil)
          raise ArgumentError, "omit unused fields instead of setting them to null"
        end
        story.shot(row["scene"], seconds: row["seconds"], line: row["line"],
                   join: row["join"], sound: row["sound"], wav: row["wav"])
      end
      story
    end

    def initialize
      @shots = []
      @frames = 0
    end

    def shot(scene, seconds:, line: nil, join: nil, sound: nil, wav: nil)
      unless (scene.is_a?(String) || scene.is_a?(Symbol)) && /\A[a-z][a-z0-9_]*\z/.match?(scene.to_s)
        raise ArgumentError, "expected a lowercase scene name"
      end
      unless (seconds.is_a?(Integer) || seconds.is_a?(Float)) && seconds >= 1 && seconds <= 600
        raise ArgumentError, "duration must be 1 to 600 seconds"
      end
      row = { "scene" => scene.to_s.dup.freeze, "seconds" => seconds }
      unless line.nil?
        raise ArgumentError, "expected caption text" unless line.is_a?(String)
        row["line"] = line.dup.freeze
      end
      unless join.nil?
        raise ArgumentError, "unknown transition" unless JOINS.include?(join.to_s)
        row["join"] = join.to_s.dup.freeze
      end
      unless sound.nil?
        raise ArgumentError, "unknown sound" unless SOUNDS.include?(sound.to_s)
        row["sound"] = sound.to_s.dup.freeze
      end
      unless wav.nil?
        unless wav.is_a?(String) && /\.wav\z/i.match?(wav) && !wav.start_with?("/") &&
            !wav.include?("\\") && !wav.include?(":") && !wav.include?("\0") &&
            !wav.split("/").include?("..")
          raise ArgumentError, "expected a relative WAV path inside the project"
        end
        row["wav"] = wav.dup.freeze
      end
      entry = Shot.new(row, @frames)
      @shots << entry
      @frames = entry.end_frame
      entry
    end

    def shots
      @shots.dup
    end

    def json
      raise ArgumentError, "empty storyboard" if @shots.empty?
      JSON.generate(@shots.map { |shot| shot.to_h })
    end

    # A voice clip can extend the scene in the Python renderer. Its measured
    # duration is required before another renderer can share the edit.
    def timed_shots
      raise ArgumentError, "empty storyboard" if @shots.empty?
      if @shots.any? { |entry| entry.wav }
        raise ArgumentError, "use Blood Motion's measured timeline for voice clips"
      end
      shots
    end

    # Bloodshot is an optional dependency supplied by the caller.
    def compose(film, background: "#090909")
      timed_shots.each do |entry|
        film.shot(entry.scene, entry.duration_ms, background: background) do |layer|
          yield entry, layer
        end
      end
      film
    end

    def webvtt
      text = "WEBVTT\n\n"
      timed_shots.each do |entry|
        next if entry.line.nil? || entry.line.empty?
        line = entry.line.gsub(/\s+/, " ").strip
        next if line.empty?
        text += "#{timestamp(entry.start_ms)} --> #{timestamp(entry.end_ms)}\n"
        text += line.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;") + "\n\n"
      end
      text
    end

    private

    def timestamp(ms)
      h = ms / 3600000
      hours = h < 10 ? "0#{h}" : h.to_s
      minutes = (100 + ms / 60000 % 60).to_s[1, 2]
      seconds = (100 + ms / 1000 % 60).to_s[1, 2]
      millis = (1000 + ms % 1000).to_s[1, 3]
      "#{hours}:#{minutes}:#{seconds}.#{millis}"
    end
  end
end
