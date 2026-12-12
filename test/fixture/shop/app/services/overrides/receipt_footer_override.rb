# frozen_string_literal: true

# The line every receipt ends with. The application loads the overrides
# by hand, as the Rails guides show, so the autoloaders ignore them.
module ReceiptFooter
  LINE = "Thank you for your order."

  def self.text = LINE
end

# A stamp defined once Action Mailer loads, as an app extends a framework.
ActiveSupport.on_load(:action_mailer) do
  class ReceiptStamp
    WORD = "Paid"

    def self.text = WORD
  end
end
