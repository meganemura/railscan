# frozen_string_literal: true

# Sends an order's receipt. Rails answers each action as a class method too.
class ReceiptMailer < ActionMailer::Base
  helper ReceiptsHelper

  def receipt(order, copy: false)
    mail(to: copy ? "copies@example.com" : "customer@example.com", subject: "Receipt #{order.id}")
  end
end
