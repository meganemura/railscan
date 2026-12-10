# frozen_string_literal: true

require "test_helper"

# The RBS the shop's facts give: the committed files are exactly what
# Signatures writes, and they validate against the Rails signatures.
class SignaturesTest < Minitest::Test
  def written = @written ||= Railscan::Signatures.of(Shop.facts, Shop.declarations)
  def order = written.fetch("order.rbs")

  # What the signatures would be if the app's own files were these.
  def written_with(app)
    Dir.mktmpdir do |dir|
      app.each { Probe.write(dir, _1, _2) }
      Railscan::Signatures.of(Shop.facts, Railscan::Declarations.read(dir, [Shop.library]))
    end
  end

  def test_the_committed_signatures_are_what_the_facts_give
    committed = Dir.glob("**/*.rbs", base: File.join(Shop::DIR, "sig/railscan")).sort.to_h do |path|
      [path, File.read(File.join(Shop::DIR, "sig/railscan", path))]
    end
    assert_equal committed, written
  end

  def test_the_signatures_validate_against_the_rails_signatures
    Dir.mktmpdir do |dir|
      written.each { Probe.write(dir, File.join("railscan", _1), _2) }
      Shop.app_signatures.each { Probe.write(dir, File.join("app", File.basename(_1)), _2) }
      FileUtils.cp(Shop::STUB, dir)
      out, status = Open3.capture2e(RbConfig.ruby, Gem.bin_path("rbs", "rbs"), "-r", "date", "-r", "bigdecimal", "-I", dir, "validate")
      assert status.success?, out
    end
  end

  def test_a_plain_class_is_written_as_its_files_define_it_without_what_the_app_declares
    assert_equal <<~RBS, written.fetch("shipping_quote.rbs")
      #{Railscan::Signatures::HEADER.chomp}
      class ::ShippingQuote
        RATES: untyped
        def carrier: () ?{ (?) -> untyped } -> untyped
        def initialize: (untyped parcel, ?untyped carrier, ?express: untyped) ?{ (?) -> untyped } -> void
        private def rate: (untyped zone) ?{ (?) -> untyped } -> untyped
        def self.cheapest: (untyped parcel, ?untyped carriers) ?{ (?) -> untyped } -> untyped
      end
    RBS
  end

  def test_a_data_class_takes_its_members_as_its_own_initialize_allows
    assert_equal <<~RBS, written.fetch("parcel.rbs")
      #{Railscan::Signatures::HEADER.chomp}
      class ::Parcel < ::Data
        def weight: () ?{ (?) -> untyped } -> untyped
        def zone: () ?{ (?) -> untyped } -> untyped
        def self.new: (untyped weight, ?untyped zone) ?{ (?) -> untyped } -> instance
                    | (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> instance
        def self.`[]`: (untyped weight, ?untyped zone) ?{ (?) -> untyped } -> instance
                     | (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> instance
        def self.members: () -> ::Array[::Symbol]
        def heavy?: () ?{ (?) -> untyped } -> untyped
        def initialize: (weight: untyped, ?zone: untyped) ?{ (?) -> untyped } -> void
      end
    RBS
  end

  def test_a_concern_runs_its_included_block_on_the_class_that_includes_it
    assert_equal <<~RBS, written.fetch("labelled.rbs")
      #{Railscan::Signatures::HEADER.chomp}
      module ::Labelled : ::ApplicationRecord
        extend ::ActiveSupport::Concern

        def self.included: (?untyped base) ?{ () [self: singleton(::ApplicationRecord)] -> untyped } -> untyped
        def label: () ?{ (?) -> untyped } -> untyped
      end
    RBS
    assert_includes written.fetch("customer.rbs"), "  include ::Labelled\n  extend ::Labelled::ClassMethods\n"
  end

  def test_a_superclass_generic_in_rbs_takes_untyped_parameters
    assert_includes written.fetch("payments/declined.rbs"), "class ::Payments::Declined < ::KeyError[untyped, untyped]\n"
    assert_includes written.fetch("dimensions.rbs"), "class ::Dimensions < ::Struct[untyped]\n"
    assert_equal "#{Railscan::Signatures::HEADER}module ::Payments\nend\n", written.fetch("payments.rbs")
  end

  # A method one of the app's own files declares is left out, and nothing
  # else is: taking the declaration away puts back that method alone.
  def test_what_the_app_declares_is_left_out_and_nothing_else
    without = written_with(Shop.app_signatures.except("sig/order.rbs", "sig/shipping_quote.rbs"))
    assert_equal ["  def summary: () ?{ (?) -> untyped } -> untyped\n"], without.fetch("order.rbs").lines - order.lines
    assert_equal [], order.lines - without.fetch("order.rbs").lines
    assert_equal ["  def price: (*untyped extras, zone: untyped, ?insured: untyped, **untyped surcharges) ?{ (?) -> untyped } -> untyped\n"],
                 without.fetch("shipping_quote.rbs").lines - written.fetch("shipping_quote.rbs").lines
    assert_equal written.keys, without.keys
  end

  # A class the app declares in full needs no file of railscan's.
  def test_a_class_the_app_declares_whole_gets_no_file
    refute written.key?("checkout.rbs")
    assert_includes written_with(Shop.app_signatures.except("sig/checkout.rbs")).fetch("checkout.rbs"),
                    "  def place: (untyped sku, untyped quantity, untyped price) ?{ (?) -> untyped } -> untyped\n"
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
    customer = written.fetch("customer.rbs")
    # The orders extend a module, so the macro takes a block too.
    assert_includes customer, "  def self.has_many: (:orders, ^() [self: ::Order::ActiveRecord_Relation] -> untyped, **untyped) ?{ () -> untyped } -> void\n" \
                              "                   | ...\n"
    assert_includes customer, "  def self.has_one: (:last_order, ^() [self: ::Order::ActiveRecord_Relation] -> untyped, **untyped) -> void\n"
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
    gift = written.fetch("gift_coupon.rbs")
    assert_includes gift, "class ::GiftCoupon < ::Coupon\n" \
                          "  extend ::ActiveRecord::Base::ClassMethods[::GiftCoupon, ::GiftCoupon::ActiveRecord_Relation, ::Integer]\n"
  end

  # Ruby's order of parameters that RBS has no spelling for takes anything
  # in that place, never a narrower list.
  def test_parameters_ruby_orders_and_rbs_cannot_spell_take_anything
    parameter = ->(kind, name = nil) { Railscan::Facts::Parameter.new(kind: kind, name: name) }
    assert_equal "(*untyped)", Railscan::Signatures.parameters([parameter.("opt", "a"), parameter.("req", "b")])
    assert_equal "(*untyped, **untyped)", Railscan::Signatures.parameters([parameter.("rest", "*"), parameter.("keyrest", "**"), parameter.("block", "&")])
    assert_equal "(untyped a, **untyped)", Railscan::Signatures.parameters([parameter.("req", "a"), parameter.("keyreq", "not a name")])
    assert_equal "(untyped, ?untyped end)", Railscan::Signatures.parameters([parameter.("req"), parameter.("opt", "end")])
  end
end
