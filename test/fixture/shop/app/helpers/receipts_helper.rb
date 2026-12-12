# frozen_string_literal: true

# What a receipt's view shows of an order. Rails mixes it into the
# mailer's views, which answer the view helpers, the routes, the other
# helpers the mailer names, and its helper methods.
module ReceiptsHelper
  def order_link(order) = link_to("Your order", order_url(order))

  def total_line(cents) = "#{store_name}: #{amount(cents)}"

  def tracking_line(number) = tracking_link(number)
end
