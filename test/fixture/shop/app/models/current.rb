# frozen_string_literal: true

# What one request is about. Rails answers its instance methods on the class.
class Current < ActiveSupport::CurrentAttributes
  attribute :customer

  def customer_name = customer&.name
end
