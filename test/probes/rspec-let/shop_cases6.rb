# A memoized helper of RSpec (let) replaced by a stub in a spec file's before
# hook where self is handed indirectly (via a local alias, `itself`, `tap`,
# `eval`, or `binding.receiver`), bypassing Outline.dynamic_lets and
# Outline.holds_self?.
# The values are what rspec-core 3.13 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      # J26: local alias of self handed to allow in before
      RSpec.describe "j26" do
        let(:x) { 1 }
        before do
          me = self
          allow(me).to receive(:x).and_return("j26")
        end
        it { x }
      end

      # J27: itself handed to allow in before
      RSpec.describe "j27" do
        let(:x) { 1 }
        before { allow(itself).to receive(:x).and_return("j27") }
        it { x }
      end

      # J28: tap yields self to allow in before
      RSpec.describe "j28" do
        let(:x) { 1 }
        before { tap { |o| allow(o).to receive(:x).and_return("j28") } }
        it { x }
      end

      # J29: eval stubs self in before
      RSpec.describe "j29" do
        let(:x) { 1 }
        before { eval("allow(self).to receive(:x).and_return(\\"j29\\")") }
        it { x }
      end

      # J30: binding.receiver handed to allow in before
      RSpec.describe "j30" do
        let(:x) { 1 }
        before { allow(binding.receiver).to receive(:x).and_return("j30") }
        it { x }
      end
    RUBY
  }
}.freeze
CASES = [
  ["J26 before me = self; allow(me)", nil, "\"j26\"", "Sigfactory::Specs::Group*L4#x"],
  ["J27 before allow(itself)", nil, "\"j27\"", "Sigfactory::Specs::Group*L14#x"],
  ["J28 before tap allow", nil, "\"j28\"", "Sigfactory::Specs::Group*L21#x"],
  ["J29 before eval allow", nil, "\"j29\"", "Sigfactory::Specs::Group*L28#x"],
  ["J30 before allow(binding.receiver)", nil, "\"j30\"", "Sigfactory::Specs::Group*L35#x"]
].freeze
