# frozen_string_literal: true

# Streams the orders of the customer the connection identifies.
class OrderChannel < ApplicationCable::Channel
  def subscribed = stream_for(current_customer)
end
