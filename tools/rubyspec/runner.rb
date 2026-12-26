# frozen_string_literal: true

# Run exactly one file through the upstream MSpec API. Keep the reporter
# independent of the built-in formatters and their extra dependencies.
require "mspec"
require "mspec/utils/script"
require "json"

class BloodRubySpecReport
  def initialize
    @rows = []
    @errors = []
    @current = nil
  end

  def before(state)
    @current = [state.description, "incomplete", 0, ""]
    @skips = MSpec.skips.size
    @passed = false
  end

  def passed(state, example)
    @passed = true
  end

  def expectation(state)
    @current[2] += 1 if @current
  end

  def exception(state)
    error = state.exception
    begin
      message = error.message.to_s
      message = message.lines.first.to_s[0, 160]
      message = "(non-UTF-8 message)" unless message.valid_encoding? && (message.ascii_only? || message.encoding == Encoding::UTF_8)
    rescue Exception
      message = "(message unavailable)"
    end
    detail = "#{error.class}: #{message}".strip
    if @current
      if @current[1] != "error"
        @current[1] = state.failure? ? "fail" : "error"
        @current[3] = detail
      end
    else
      @errors << [state.description, detail]
    end
  end

  def after(state)
    if @current[1] == "incomplete"
      if MSpec.skips.size > @skips || !state.example
        @current[1] = "skip"
      elsif @passed && @current[2] > 0
        @current[1] = "pass"
      end
    end
    @rows << @current
    @current = nil
  end

  def emit
    @errors << ["unfinished example", @current[0]] if @current
    # Write after MSpec finishes. The parent also checks the exit status,
    # which catches exceptions from at_exit and incomplete VM runs.
    data = [RUBY_ENGINE, RUBY_VERSION, RUBY_ENGINE_VERSION, MSpec::VERSION.to_s, MSpec.exit_code,
            MSpec.skips.size, @rows, @errors]
    STDOUT.puts "\nBLOOD_RUBYSPEC_RESULT " + JSON.generate(data)
  end
end

report = BloodRubySpecReport.new
[:before, :expectation, :exception, :passed, :after].each do |name|
  MSpec.register(name, report)
end
MSpec.register_files([File.expand_path(ARGV.shift)])
MSpec.process
report.emit
exit MSpec.exit_code
