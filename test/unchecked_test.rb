# frozen_string_literal: true

require "test_helper"

# Which query calls railscan could not check, and what can be said for
# sure about why, on plain Steep with the stand-in for the Rails
# signatures.
class UncheckedTest < Minitest::Test
  RBS = <<~RBS
    class Probe
      @loose: untyped
      def initialize: (untyped customer) -> void
      def declared: (untyped order) -> untyped
      def reassigned: (untyped order) -> untyped
      def in_block: (Array[untyped] orders) -> untyped
      def loose: () -> untyped
      def via_loose: () -> untyped
      def missing: () -> untyped
      def chained: () -> untyped
      def typed: () -> untyped
    end

    class Box
      def where: (untyped) -> untyped
    end
  RBS

  RUBY = <<~RUBY
    class Probe
      def initialize(customer)
        @customer = customer
      end

      def stored = @customer.orders.where(status: "paid")
      def kept = @loose.where(id: 1)
      def unsigned(order) = order.where(id: 1)
      def self.unsigned_class(scope) = scope.order(:placed_at)
      def declared(order) = order.where(id: 1)

      def reassigned(order)
        order = order.itself
        order.where(id: 1)
      end

      def in_block(orders) = orders.map { |order| order.pluck(:id) }
      def loose = nil
      def via_loose = loose.where(id: 1)
      def missing = nope.find_by(id: 1)

      def chained = @customer
        .orders
        .includes(:line_items)

      def typed
        Order.where(status: "paid").pluck(:id)
        Order.where.not(note: nil)
        @customer.orders.update(note: nil)
        Box.new.where(id: 1)
      end
    end
  RUBY

  def test_each_unchecked_call_says_what_its_receiver_is_when_that_is_sure
    report = Probe.unchecked(RUBY, rbs: RBS)
    assert_equal [
      "app/probe.rb:6:32: where is not checked: @customer.orders is untyped; Probe declares no type for @customer",
      "app/probe.rb:7:20: where is not checked: @loose is untyped; @loose is an instance variable",
      "app/probe.rb:8:30: where is not checked: order is untyped; order is a parameter of Probe#unsigned, which has no signature",
      "app/probe.rb:9:41: order is not checked: scope is untyped; scope is a parameter of Probe.unsigned_class, which has no signature",
      "app/probe.rb:10:30: where is not checked: order is untyped; order is a parameter of Probe#declared",
      "app/probe.rb:14:10: where is not checked: order is untyped; order is a local variable",
      "app/probe.rb:17:52: pluck is not checked: order is untyped; order is a local variable",
      "app/probe.rb:19:24: where is not checked: loose is untyped; Probe#loose returns untyped",
      "app/probe.rb:20:21: find_by is not checked: nope is untyped; it is the result of a call to nope",
      "app/probe.rb:24:5: includes is not checked: @customer.orders is untyped; Probe declares no type for @customer"
    ], report.entries.map(&:to_s)
    assert_equal "checked 2 of 12 query calls", report.summary
  end

  def test_an_entry_carries_the_same_as_fields
    report = Probe.unchecked(RUBY, rbs: RBS)
    assert_equal({ path: "app/probe.rb", line: 9, column: 41, method: "order", receiver: "scope",
                   kind: "unsigned_parameter", name: "scope", owner: "Probe.unsigned_class" }, report.entries[3].to_h)
    assert_equal({ path: "app/probe.rb", line: 14, column: 10, method: "where", receiver: "order",
                   kind: "local_variable", name: "order" }, report.entries[5].to_h)
  end
end
