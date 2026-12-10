# frozen_string_literal: true

require "test_helper"

# railscan owns sig/railscan/: it writes what the facts give, leaves a file
# that is already right untouched, and removes what the facts no longer give.
class WorkspaceTest < Minitest::Test
  def test_writing_twice_changes_nothing_the_second_time
    Dir.mktmpdir do |dir|
      workspace = Railscan::Workspace.new(dir)
      written = workspace.write_signatures(Shop.facts)
      assert_equal Railscan::Signatures.of(Shop.facts).keys.map { "sig/railscan/#{_1}" }, written
      assert_equal [], workspace.write_signatures(Shop.facts)
      assert_nil workspace.stale_signature(Shop.facts)
    end
  end

  # Ruby's default external encoding can be US-ASCII, as it is with LANG
  # unset; a label outside ASCII must still compare equal on the second run.
  def test_a_label_outside_ascii_is_written_once
    Dir.mktmpdir do |dir|
      order = Shop.facts.model("Order") or flunk
      attributes = order.attributes.map { _1.name == "note" ? _1.with(reads: %("済み"), writes: %("済み")) : _1 }
      facts = Shop.facts.with(models: Shop.facts.models.map { _1 == order ? order.with(attributes: attributes) : _1 })
      workspace = Railscan::Workspace.new(dir)
      assert_includes workspace.write_signatures(facts), "sig/railscan/order.rbs"
      assert_equal [], workspace.write_signatures(facts)
      assert_nil workspace.stale_signature(facts)
    end
  end

  def test_a_removed_model_takes_its_file_with_it
    Dir.mktmpdir do |dir|
      workspace = Railscan::Workspace.new(dir)
      workspace.write_signatures(Shop.facts)
      without = Shop.facts.with(models: Shop.facts.models.reject { _1.name == "GiftCoupon" })
      assert_equal "sig/railscan/gift_coupon.rbs", workspace.stale_signature(without)
      assert_equal ["sig/railscan/gift_coupon.rbs"], workspace.write_signatures(without)
      refute File.exist?(File.join(dir, "sig/railscan/gift_coupon.rbs"))
    end
  end

  def test_a_hand_edit_is_stale_and_is_written_over
    Dir.mktmpdir do |dir|
      workspace = Railscan::Workspace.new(dir)
      workspace.write_signatures(Shop.facts)
      File.write(File.join(dir, "sig/railscan/order.rbs"), "class ::Order\nend\n")
      File.write(File.join(dir, "sig/railscan/stray.rbs"), "")
      assert_equal "sig/railscan/order.rbs", workspace.stale_signature(Shop.facts)
      assert_equal %w[sig/railscan/order.rbs sig/railscan/stray.rbs], workspace.write_signatures(Shop.facts)
      assert_nil workspace.stale_signature(Shop.facts)
    end
  end

  def test_the_facts_name_the_input_that_changed
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      workspace = Railscan::Workspace.new(dir)
      assert_nil workspace.changed_input(Shop.facts)
      File.write(File.join(dir, "app/models/refund.rb"), "class Refund < ApplicationRecord\nend\n")
      assert_equal "app/models/refund.rb", workspace.changed_input(Shop.facts)
      FileUtils.rm(File.join(dir, "app/models/refund.rb"))
      FileUtils.rm(File.join(dir, "config/railscan.rb"))
      assert_equal "config/railscan.rb", workspace.changed_input(Shop.facts)
      FileUtils.cp(File.join(Shop::DIR, "config/railscan.rb"), File.join(dir, "config"))
      File.write(File.join(dir, "db/schema.rb"), "\n", mode: "a")
      assert_equal "db/schema.rb", workspace.changed_input(Shop.facts)
    end
  end
end
