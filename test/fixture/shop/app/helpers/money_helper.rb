# frozen_string_literal: true

# How a view writes an amount. The receipt's helper calls it, since the
# mailer's views mix in both.
module MoneyHelper
  def amount(cents) = format("%d cents", cents)
end
