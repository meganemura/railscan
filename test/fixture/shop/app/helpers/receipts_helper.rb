# frozen_string_literal: true

# What a receipt's view shows of an order. Rails mixes it into the
# mailer's views, which answer the view helpers and the routes.
module ReceiptsHelper
  def order_link(order) = link_to("Your order", order_url(order))
end
