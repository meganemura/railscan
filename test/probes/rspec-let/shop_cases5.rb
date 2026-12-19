# A memoized helper of RSpec (let) replaced by a stub in config.before where
# self is handed indirectly (via a local alias, `itself`, `tap`, or `eval`),
# bypassing Outline.adds_lets and Outline.holds_self?.
# The values are what rspec-core 3.13 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~RUBY,
      require "rspec/rails"
      RSpec.configure do |config|
        config.before(:each, :j22) do
          me = self
          allow(me).to receive(:x).and_return("j22")
        end
        config.before(:each, :j23) do
          allow(itself).to receive(:x).and_return("j23")
        end
        config.before(:each, :j24) do
          tap { |o| allow(o).to receive(:x).and_return("j24") }
        end
        config.before(:each, :j25) do
          eval("allow(self).to receive(:x).and_return(\\"j25\\")")
        end
      end
    RUBY
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      # J22: local alias of self handed to allow in config.before
      RSpec.describe "j22", :j22 do
        let(:x) { 1 }
        it { x }
      end

      # J23: itself handed to allow in config.before
      RSpec.describe "j23", :j23 do
        let(:x) { 1 }
        it { x }
      end

      # J24: tap yields self to allow in config.before
      RSpec.describe "j24", :j24 do
        let(:x) { 1 }
        it { x }
      end

      # J25: eval stubs self in config.before
      RSpec.describe "j25", :j25 do
        let(:x) { 1 }
        it { x }
      end
    RUBY
  }
}.freeze
CASES = [
  ["J22 config.before me = self; allow(me)", nil, "\"j22\"", "Sigfactory::Specs::Group*L4#x"],
  ["J23 config.before allow(itself)", nil, "\"j23\"", "Sigfactory::Specs::Group*L10#x"],
  ["J24 config.before tap allow", nil, "\"j24\"", "Sigfactory::Specs::Group*L16#x"],
  ["J25 config.before eval allow", nil, "\"j25\"", "Sigfactory::Specs::Group*L22#x"]
].freeze
