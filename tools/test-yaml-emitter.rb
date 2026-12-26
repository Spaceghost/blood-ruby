# frozen_string_literal: true

# Exercise the final write separately from Active Record so all Psych errors,
# option combinations and user-supplied sinks are visible.
require "psych"
require "stringio"
require "date"

class YAMLFixture
  def encode_with(coder)
    coder.tag = "!fixture"
    coder["label"] = "雪"
  end
end

class BrokenSink
  def write(*)
    raise IOError, "closed sink"
  end
end

def snapshot(value)
  [value.class.name, value.encoding.name, value.frozen?, value.b]
end

def capture
  yield
rescue StandardError => e
  [:error, e.class.name, e.message]
end

def observe
  shared = [42, "value"].freeze
  cycle = []
  cycle << cycle
  values = [
    nil, false, true, 0, -(2**180), -0.0, Float::INFINITY, Float::NAN, :tag,
    "string", "a\nb\n", "🤘🏽 赤", "octets\x00\xFE".b, "\0\t\\\"'|", "a: " * 160,
    [], {}, { "owner" => "anne", "votes" => [1, 2, 3] }, [shared, shared], cycle,
    Date.new(2026, 4, 2), Time.utc(2026, 4, 2, 13, 37), YAMLFixture.new
  ]
  checks = []
  [{}, { indentation: 3 }, { line_width: 12 }, { canonical: true }, { header: true },
   { line_width: -1, indentation: 9 }, { indentation: 0 }].each do |options|
    values.each do |value|
      checks << capture { snapshot(Psych.dump(value, options.dup)) }
      checks << capture { snapshot(Psych.safe_dump(value, options.dup)) }
      checks << capture do
        snapshot(Psych.safe_dump(value, **options, permitted_classes: [Symbol, Date, Time, YAMLFixture], aliases: true))
      end
      [Encoding::UTF_8, Encoding::BINARY].each do |encoding|
        checks << capture do
          io = StringIO.new(String.new("before.", encoding: encoding))
          io.seek(0, IO::SEEK_END)
          result = Psych.dump(value, io, options.dup)
          [result.equal?(io), io.pos, snapshot(io.string)]
        end
      end
    end
  end
  checks << capture { snapshot(Psych.dump_stream(nil, "first", [1, 2])) }
  tree = Psych.parse_stream("---\n- aa\n- 'bb'\n---\ntext\n")
  checks << capture { snapshot(tree.yaml) }
  checks << capture { snapshot(tree.yaml(false)) }
  checks << capture { snapshot(tree.to_yaml) }
  checks << capture { tree.yaml(BrokenSink.new) }
  checks << capture { tree.yaml(StringIO.new("closed", "r")) }
  checks << capture { Psych.safe_dump([shared, shared], aliases: false) }
  checks << capture { Psych.safe_dump(YAMLFixture.new) }
  checks
end

stream = Psych::Nodes::Stream
writer = stream.instance_method(:yaml)
loaders = [Psych.method(:safe_load), Psych.method(:load), Psych.method(:unsafe_load)]
expected = observe
abort "missing restriction checks" unless expected.last(2).all? { |row| row.first == :error }
require "blood_ruby/active_support"
adapter = BloodRuby::ActiveSupport
applicable = RUBY_ENGINE == "ruby" && Psych::VERSION == "5.2.2"
abort "changed writer on require" unless stream.instance_method(:yaml) == writer
2.times { adapter.install! }
abort "wrong Psych selection" unless adapter.enabled?(:yaml) == applicable
abort "unexpected writer owner" unless stream.instance_method(:yaml).owner == (applicable ? adapter::FastStream : writer.owner)
abort "overrode a loader" unless loaders == [Psych.method(:safe_load), Psych.method(:load), Psych.method(:unsafe_load)]
actual = observe
bad = expected.each_index.reject { |i| expected[i] == actual[i] }
bad.first(5).each { |i| warn "#{i} expected #{expected[i].inspect}, got #{actual[i].inspect}" }
abort "#{bad.size} YAML mismatches" unless bad.empty? && actual.size == expected.size
adapter.install!(:underscore)
abort "writer left active" unless stream.instance_method(:yaml) == writer
if applicable
  adapter.install!(:yaml)
  abort "selection leaked" unless adapter.enabled?(:yaml) && !adapter.underscore?
  threads = 4.times.map do
    Thread.new do
      25.times do
        out = Psych.safe_dump(["foo", "赤", 2])
        raise "thread output" unless Psych.safe_load(out) == ["foo", "赤", 2]
      end
    end
  end
  threads.each(&:value)
  adapter.disable!
  abort "writer not restored" unless stream.instance_method(:yaml) == writer
  custom = Module.new do
    def yaml(*)
      "custom"
    end
  end
  stream.prepend(custom)
  adapter.install!(:yaml)
  abort "overrode a custom writer" if adapter.enabled?(:yaml) || Psych.dump(1) != "custom"
end
adapter.disable!
puts "#{expected.size} YAML comparisons passed (Psych #{Psych::VERSION}, stream optimization #{applicable ? 'on' : 'off'})"
