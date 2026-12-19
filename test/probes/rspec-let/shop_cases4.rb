# A memoized helper of RSpec (let) replaced by a hook or stub that
# reaches the example without passing `self` directly: `config.before`
# calling `extend` or `define_singleton_method`, or `allow` on
# `example.example_group_instance` in `config.before` or `before`.
# The values are what rspec-core 3.13 and rspec-mocks 3.13 give at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => <<~RUBY,
      require "rspec/rails"
      module StrX
        def x = "m"
      end
      RSpec.configure do |config|
        config.before(:each, :ext) { extend StrX }
        config.before(:each, :dsm) { define_singleton_method(:x) { "d" } }
        config.before(:each, :egi) { |ex| allow(ex.example_group_instance).to receive(:x).and_return("e") }
      end
    RUBY
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe "h1", :ext do
        let(:x) { 1 }
        it { x }
      end

      RSpec.describe "h2", :dsm do
        let(:x) { 1 }
        it { x }
      end

      RSpec.describe "h3", :egi do
        let(:x) { 1 }
        it { x }
      end

      RSpec.describe "h4" do
        let(:x) { 1 }
        before { |ex| allow(ex.example_group_instance).to receive(:x).and_return("f") }
        it { x }
      end
    RUBY
  }
}.freeze
CASES = [
  ["H1 config.before extend", nil, "\"m\"", "Sigfactory::Specs::Group*L3#x"],
  ["H2 config.before define_singleton_method", nil, "\"d\"", "Sigfactory::Specs::Group*L8#x"],
  ["H3 config.before example_group_instance allow", nil, "\"e\"", "Sigfactory::Specs::Group*L13#x"],
  ["H4 before example_group_instance allow", nil, "\"f\"", "Sigfactory::Specs::Group*L18#x"]
].freeze
