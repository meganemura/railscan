# frozen_string_literal: true

require "test_helper"

# The RBS the shop's facts give: the committed files are exactly what
# Signatures writes, and they validate against the Rails signatures.
class SignaturesTest < Minitest::Test
  def order = @order ||= Railscan::Signatures.of(Shop.facts).fetch("order.rbs")

  def test_the_committed_signatures_are_what_the_facts_give
    committed = Dir.glob("**/*.rbs", base: File.join(Shop::DIR, "sig/railscan")).sort.to_h do |path|
      [path, File.read(File.join(Shop::DIR, "sig/railscan", path))]
    end
    assert_equal committed, Railscan::Signatures.of(Shop.facts)
  end

  def test_the_signatures_validate_against_the_rails_signatures
    Dir.mktmpdir do |dir|
      Railscan::Signatures.of(Shop.facts).each { Probe.write(dir, File.join("railscan", _1), _2) }
      FileUtils.cp(Shop::STUB, dir)
      FileUtils.cp(File.join(Shop::DIR, "sig/values.rbs"), dir)
      out, status = Open3.capture2e(RbConfig.ruby, Gem.bin_path("rbs", "rbs"), "-r", "date", "-r", "bigdecimal", "-I", dir, "validate")
      assert status.success?, out
    end
  end

  def test_an_attribute_reads_one_type_and_takes_another
    assert_includes order, "  def status: () -> (\"pending\" | \"paid\" | \"shipped\")\n"
    assert_includes order, "  def status=: ((\"pending\" | \"paid\" | \"shipped\" | :pending | :paid | :shipped)) -> " \
                           "(\"pending\" | \"paid\" | \"shipped\" | :pending | :paid | :shipped)\n"
    assert_includes order, "  def placed_at: () -> ::ActiveSupport::TimeWithZone?\n"
    assert_includes order, "  def coupon_id: () -> ::Integer?\n"
    assert_includes order, "  def self.find: ((::Order::Id | ::Integer | ::String) id) -> ::Order\n"
  end

  def test_a_scoped_association_runs_its_lambda_on_the_target_relation
    customer = Railscan::Signatures.of(Shop.facts).fetch("customer.rbs")
    assert_includes customer, "  def self.has_many: (:orders, ^() [self: ::Order::ActiveRecord_Relation] -> untyped, **untyped) -> void\n" \
                              "                   | ...\n"
  end

  def test_each_model_has_a_relation_and_a_collection_proxy
    assert_includes order, "class ::Order::ActiveRecord_Relation < ::ActiveRecord::Relation\n" \
                           "  include ::Enumerable[::Order]\n" \
                           "  include ::ActiveRecord::Relation::Methods[::Order, ::Order::Id]\n"
    assert_includes order, "class ::Order::ActiveRecord_Associations_CollectionProxy < ::ActiveRecord::Associations::CollectionProxy\n"
  end

  def test_reflect_records_what_the_keyword_lists_leave_out
    require "railscan/reflect"
    assert_equal Railscan::Signatures::KEYWORD, Railscan::Reflect::KEYWORD
  end

  def test_a_class_of_single_table_inheritance_stands_on_its_parent
    gift = Railscan::Signatures.of(Shop.facts).fetch("gift_coupon.rbs")
    assert_includes gift, "class ::GiftCoupon < ::Coupon\n" \
                          "  extend ::ActiveRecord::Base::ClassMethods[::GiftCoupon, ::GiftCoupon::ActiveRecord_Relation, ::Integer]\n"
  end
end
