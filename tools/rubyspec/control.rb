# frozen_string_literal: true

# A harness that silently drops a failure is worse than a failed run.
# Validate the event stream against these known outcomes before each run.
describe "RubySpec runner control" do
  it("passes") { 2.should == 2 }
  it "exposes the engine's signed integer boundaries" do
    bits = RUBY_ENGINE == "blood-ruby" ? 63 : 62
    fixnum_max.should == (1 << bits) - 1
    fixnum_min.should == -(1 << bits)
    (fixnum_max + 1).should == -fixnum_min
  end
  it("fails") { 2.should == 3 }
  it("detects a negative expectation") { 2.should_not == 2 }
  it("uses predicate matchers") { "abc".should.start_with?("a") }
  it("rejects a false predicate") { "abc".should.end_with?("a") }
  it("detects a missing exception") { -> { 1 }.should.raise(ArgumentError) }
  it("matches an exception") { -> { raise ArgumentError, "test" }.should.raise(ArgumentError) }
  it("forwards operators") { 1.should < 2 }
  it("rejects an invalid comparison") { 1.should > 2 }
  it("checks regular expressions") { "abc".should =~ /b/ }
  it("rejects an unmatched pattern") { "abc".should =~ /x/ }
  it("records an uncaught exception") { raise "control error" }
  it("requires an expectation") { 3 }
  it("skips") { skip "control" }

  ruby_version_is "3.3" do
    it("evaluates an applicable guard") { true.should == true }
  end

  ruby_version_is "3.3"..."3.5" do
    it("matches a version range") { true.should == true }
  end

  ruby_version_is "3.0"..."3.4" do
    it("respects an exclusive upper bound") { raise "bad version range" }
  end

  ruby_version_is "99.0" do
    it("does not evaluate an inapplicable guard") { raise "bad version guard" }
  end
end
# Exercise MSpec's verification hooks as well as the example body.
describe "RubySpec verifier control" do
  it "verifies calls" do
    receiver = mock("receiver")
    receiver.should_receive(:visit).with(17).and_return(:ok)
    receiver.visit(17).should == :ok
  end

  it "rejects a missing call" do
    receiver = mock("receiver")
    receiver.should_receive(:visit)
    true.should == true
  end

  it "handles an example without a body"
end

describe "RubySpec teardown control" do
  after(:each) { raise "teardown error" }
  it("overrides an earlier pass") { true.should == true }
end
