# frozen_string_literal: true

# One line for a record's errors, mixed into a class of Active Model that no
# class of the shop descends from.
module ErrorSummary
  def summary
    full_messages.join(", ")
  end
end

ActiveModel::Errors.include ErrorSummary
