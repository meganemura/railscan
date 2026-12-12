# frozen_string_literal: true

require "test_helper"

# Plain Steep on the lambdas of rate_limit: Rails runs them on the
# controller that takes the request, so a call in one is checked on it.
class RateLimitTest < Minitest::Test
  CONTROLLERS = [
    Railscan::Facts::Namespace.new(
      name: "ApplicationController", kind: "class", superclass: "ActionController::Base", includes: [], extends: [], self_type: nil,
      constants: [], defined_methods: [], record: nil, url_helpers: nil, generated_methods: [], mailer_actions: []
    ),
    Railscan::Facts::Namespace.new(
      name: "OrdersController", kind: "class", superclass: "ApplicationController", includes: [], extends: [], self_type: nil, constants: [],
      defined_methods: [Railscan::Facts::Method.new(name: "too_many", singleton: false, visibility: "private", parameters: [])],
      record: nil, url_helpers: nil, generated_methods: [], mailer_actions: []
    )
  ].freeze

  def test_a_lambda_of_rate_limit_runs_on_the_controller
    facts = Shop.facts.with(namespaces: (Shop.facts.namespaces + CONTROLLERS).sort_by(&:name))
    ruby = <<~RUBY
      class ApplicationController < ActionController::Base
      end

      class OrdersController < ApplicationController
        rate_limit to: 3, within: 60, by: -> { too_many }, with: -> { too_many.to_s }
        rate_limit to: 3, within: 60, with: -> { too_mny }
        rate_limit to: 3, within: 60, with: :too_many

        private

        def too_many = nil
      end
    RUBY
    assert_equal ["app/probe.rb:6:43: [error] Type `::OrdersController` does not have method `too_mny`"],
                 Probe.check(ruby, facts: facts).map(&:to_s)
  end
end
