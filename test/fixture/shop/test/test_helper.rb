# frozen_string_literal: true

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # A customer with one placed order, for a test to query.
    def regular(name = "aki")
      customer = Customer.create!(name: name, email: "#{name}@example.com")
      customer.orders.create!(total: Money.new(1200), placed_at: Time.current)
      customer
    end
  end
end
