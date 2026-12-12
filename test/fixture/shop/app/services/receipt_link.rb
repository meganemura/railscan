# frozen_string_literal: true

# Where a customer reads an order's receipt: a class that includes the app's
# route helpers, as a controller does, and calls one on the module of
# route helpers itself, as a model or a job does. Its host is an option the
# app sets on its configuration.
class ReceiptLink
  include Rails.application.routes.url_helpers

  def initialize(order)
    @order = order
  end

  def path = order_path(@order)

  def self.path_of(order) = Rails.application.routes.url_helpers.order_path(order)

  def self.host = Rails.application.config.receipt_host
end
