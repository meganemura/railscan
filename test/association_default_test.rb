# frozen_string_literal: true

require "test_helper"

# Rails runs the default lambda of a belongs_to on the record, so a call in
# it is checked on the model.
class AssociationDefaultTest < Minitest::Test
  def test_a_default_lambda_runs_on_the_record
    models = Shop.facts.models.map do |model|
      next model unless model.name == "Order"

      model.with(associations: model.associations.map { _1.name == "customer" ? _1.with(defaulted: true) : _1 })
    end
    ruby = <<~RUBY
      class Order < ApplicationRecord
        belongs_to :customer, default: -> { line_items.first&.order&.customer }
        belongs_to :customer, default: -> { coupn }
      end
    RUBY
    assert_equal ["app/probe.rb:3:38: [error] Type `::Order` does not have method `coupn`"],
                 Probe.check(ruby, facts: Shop.facts.with(models: models)).map(&:to_s)
  end
end
