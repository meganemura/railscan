# frozen_string_literal: true

# Sends an order's receipt. Rails answers each action as a class method too.
class ReceiptMailer < ActionMailer::Base
  include OrderMention

  helper ReceiptsHelper, MoneyHelper
  helper_method :store_name

  def receipt(order, copy: false)
    mail(to: copy ? "copies@example.com" : "customer@example.com", subject: "Receipt #{order.id}")
  end

  private

  def store_name = "Shop"
end
