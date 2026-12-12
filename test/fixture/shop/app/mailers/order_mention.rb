# frozen_string_literal: true

# A line that points at an order. Rails gives each mailer class the route
# helpers, not ActionMailer::Base, so the module may call them because
# every mailer that includes it has them.
module OrderMention
  def order_mention(order) = "See your order at #{order_url(order)}"
end
