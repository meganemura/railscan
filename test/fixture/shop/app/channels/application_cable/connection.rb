# frozen_string_literal: true

module ApplicationCable
  # The connection names the customer it serves, and every channel on it
  # answers current_customer.
  class Connection < ActionCable::Connection::Base
    identified_by :current_customer
  end
end
