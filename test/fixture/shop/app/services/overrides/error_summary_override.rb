# frozen_string_literal: true

# One line for a record's errors, mixed into a class of Active Model that no
# class of the shop descends from.
module ErrorSummary
  def summary
    full_messages.join(", ")
  end
end

ActiveModel::Errors.include ErrorSummary

# Each message once, prepended so it runs before the class's own method.
module DistinctMessages
  def full_messages
    super.uniq
  end
end

ActiveModel::Errors.prepend DistinctMessages
