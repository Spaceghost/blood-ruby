# frozen_string_literal: true

# Each use of the shared group must inherit its own enclosing hooks.
# A shallow copy without ContextState#initialize_copy reuses the first
# parent's cached before/after blocks. The expected order is independent
# of those hooks so that replaying the first setup twice cannot pass.
expected = [:first, :second]
events = []

describe :blood_shared_hooks, shared: true do
  describe "inside a shared child" do
    it "runs the current parent setup" do
      @token.should == expected.shift
      events << @token
    end
  end
end

describe "first parent" do
  before(:all) { @token = :first }
  after(:each) { events << :first_end }
  it_behaves_like :blood_shared_hooks, :unused
end

describe "second parent" do
  before(:all) { @token = :second }
  after(:each) { events << :second_end }
  it_behaves_like :blood_shared_hooks, :unused
end

describe "after both shared groups" do
  it "ran both setups and both teardowns once in order" do
    events.should == [:first, :first_end, :second, :second_end]
  end
end
