# frozen_string_literal: true

require "test_helper"
require "hegel"

# Shop specs exercise the link from a required configuration to a group.
# The fixtures stand in for RSpec. No example or helper runs here.
class SpecMixinsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def outlines(files)
    Dir.mktmpdir do |dir|
      files.each { |path, text| Probe.write(dir, path, text) }
      workspace = Sigfactory::Workspace.new(dir)
      groups = workspace.outlines(Shop.facts, files.keys).select { _1.name.start_with?("Sigfactory::Specs::") }
      [groups.map { |group| group.includes.map(&:path) }, workspace.helper_refusals]
    end
  end

  def test_only_loaded_modules_on_the_selected_groups
    Hegel.test(test_cases: 45, seed: 13) do |tc|
      filter = tc.draw(sampled_from([nil, :order, :cart]))
      type = tc.draw(sampled_from([nil, :order, :cart]))
      loaded = tc.draw(sampled_from([true, false]))
      groups, refusals = outlines(
        "spec/support/discount.rb" => <<~RUBY,
          RSpec.configure do |settings|
            settings.include ::Labelled#{", type: :#{filter}" if filter}
          end
        RUBY
        "spec/shop.rb" => 'Rails.root.glob("spec/support/**/*.rb").sort.each { |path| require path }',
        "spec/checkout_spec.rb" => <<~RUBY
          #{"require 'shop'" if loaded}
          RSpec.describe Order#{", type: :#{type}" if type} do
          end
        RUBY
      )
      assert_empty refusals
      expected = loaded && (!filter || filter == type) ? ["::Labelled"] : []
      assert_equal [expected], groups
    end
  end

  def test_the_helper_cannot_supply_its_own_evidence
    groups, refusals = outlines(
      "spec/shop.rb" => <<~RUBY,
        module Discount; end
        RSpec.configure do |config|
          config.include Discount
          config.include helper
          config.include Labelled if enabled?
          config.include Labelled, type: chosen
          config.include Labelled, type: :order, slow: true
        end
      RUBY
      "spec/checkout_spec.rb" => <<~RUBY
        require "shop"
        describe Order, type: :order do
        end
      RUBY
    )
    assert_equal [[]], groups
    assert_equal 5, refusals.size
    assert_equal ["spec/shop.rb"], refusals.map(&:first).uniq
    assert_match(/booted app/, refusals.first.last.reason)
  end
end
