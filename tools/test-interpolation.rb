# frozen_string_literal: true

# Compare actual I18n calls. Capture observable behaviour as well as the bytes.
require "blood_ruby/active_support"

A = BloodRuby::ActiveSupport
class TemplateString < String
  def gsub(*) = "override"
end
I18n.enforce_available_locales = false
I18n.backend.store_translations(:en, ticket: "%{who} closed #%{id}", plain: "ready")

def result(original)
  text = yield
  [text.class, text.b, text.encoding.name, text.frozen?, text.equal?(original)]
rescue StandardError => error
  [error.class, error.respond_to?(:key) ? error.key : nil]
end

def samples
  values = { who: "O’Connor", id: 1274, done: false, open: true, label: nil,
             a: "%{id}%", b: " \0 ", "space" => "ignored", :"who|a" => "staff" }.freeze
  normal = values.reject { |k, _| String === k || k == :b }
  rows = []
  templates = ["", "100%", "{{who}}", "%", "%%", "%%%", "%%%%", "%{who}", "%%{who}",
               "%{a}%{id}%%", "%%%{id}", "%{who|a}", "%{done}%{open}%{label}", "%{b}",
               "%{missing} %{who}", "%{space}", "%{scope}", "%{default}", "%{raise}",
               "%{}", "%{ who }", "%{a-b}", "%{雪}", "%<who>s", "%<id>08d", "%<id>5.2f",
               "%<missing>d", "%{id}+" * 64, "%%" * 65, "Ω%{who}\0%{id}", "%{who}\xff",
               "%{who}".b, "%{id}".encode("US-ASCII"), "%{id}".encode("UTF-16LE")]
  rng = Random.new(711)
  tokens = %w[%{who} %{id} %{who|a} 雪 %{done} %{open} %{label} %{a} ! %% _]
  384.times do
    templates << Array.new(rng.rand(1..32)) { tokens.sample(random: rng) }.join.freeze
  end
  templates.each do |word|
    rows << result(word) { I18n.interpolate(word, normal) }
    rows << result(word) { I18n.interpolate_hash(word, values) }
    rows << result(word) { I18n.interpolate_hash(word, normal) }
  end
  rows << result(nil) { I18n.t(:ticket, who: "Sam", id: 9) }
  rows << result(nil) { I18n.t(:plain) }
  rows << result(nil) { I18n.interpolate("%{who}", []) }
  rep = "%{who} %{who} / %%"
  calls = []
  cb = { who: ->(args) { calls << args.size; calls.size } }
  rows << result(rep) { I18n.interpolate(rep, cb) }
  rows << calls.dup
  raise "callback count" unless calls == [1, 1]
  dynamic = { who: "abc".dup }
  rows << result(rep) { I18n.interpolate(rep, dynamic) }
  dynamic[:who].replace("東京")
  rows << result(rep) { I18n.interpolate(rep, dynamic) }
  dynamic[:who] = "z" * 8192
  rows << result(rep) { I18n.interpolate(rep, dynamic) }

  original = I18n.config.missing_interpolation_argument_handler
  begin
    missed = []
    I18n.config.missing_interpolation_argument_handler = lambda do |key, _values, text|
      missed << [key, text.equal?(rep)]
      "missing"
    end
    rows << result(rep) { I18n.interpolate(rep, {}) }
    rows << missed
    raise "missing key handler" unless missed == [[:who, true], [:who, true]]
  ensure
    I18n.config.missing_interpolation_argument_handler = original
  end

  # These cases require Ruby dispatch. Falling through must happen before
  # evaluating a callable or applying an override.
  custom = { who: "base" }
  def custom.[](key) = super.upcase
  rows << result(rep) { I18n.interpolate(rep, custom) }
  word = TemplateString.new("%{who}")
  rows << result(word) { I18n.interpolate(word, normal) }
  key = String.new("callable")
  def key.call(_arguments) = "override"
  rows << result(rep) { I18n.interpolate(rep, { who: key }) }
  extra = I18n.config.interpolation_patterns
  begin
    I18n.config.interpolation_patterns = extra.dup
    I18n.config.interpolation_patterns << /\{\{(\w+)\}\}/
    rows << result(rep) { I18n.interpolate("{{who}} / %{id}", normal) }
    I18n.config.interpolation_patterns.clear
    rows << result(rep) { I18n.interpolate(rep, normal) }
  ensure
    I18n.config.interpolation_patterns = extra
  end
  rows
end

def check_samples(reference)
  actual = samples
  raise "sample count" unless actual.size == reference.size
  actual.zip(reference).each_with_index do |(a, b), i|
    raise "interpolation mismatch #{i}: #{a.inspect[0, 140]} vs #{b.inspect[0, 140]}" if a != b
  end
end

# Check which calls cross the FFI boundary, independently of output parity.
def check_ffi_routing
  calls = []
  observer = Module.new
  observer.define_method(:interpolate) do |template, values|
    calls << template
    super(template, values)
  end
  BloodRuby::Inflector.singleton_class.prepend(observer)
  dense = ("%{who}" * 10).ljust(96).freeze
  short = dense[0, 95]
  sparse = ("%{who}" * 9).ljust(512)
  escaped = ("%%" * 5).ljust(96)
  [short, sparse, dense, escaped].each do |template|
    original = template.dup
    result = I18n.interpolate(template, { who: "José" })
    raise "template mutated" unless template == original && template.encoding == original.encoding
    raise "interpolation mismatch" unless result == original.gsub("%{who}", "José").gsub("%%", "%")
  end
  raise "unexpected FFI calls" unless calls == [dense, escaped]
ensure
  observer.send(:remove_method, :interpolate)
end

owner = I18n.method(:interpolate_hash).owner
baseline = samples
A.install!(:interpolate_hash)
raise "missing scanner" unless A.enabled?(:interpolate_hash) && I18n.method(:interpolate_hash).owner == A::FastInterpolation
check_samples(baseline)
check_ffi_routing if %w[jruby truffleruby].include?(RUBY_ENGINE)
A.install!(:transliterate)
raise "scanner still installed" if A.enabled?(:interpolate_hash)
check_samples(baseline)
A.install!(*A::METHODS)
check_samples(baseline)
A.disable!
raise "original owner changed" unless I18n.method(:interpolate_hash).owner == owner
check_samples(baseline)
puts "#{baseline.size} I18n interpolation samples matched in four installation states"
