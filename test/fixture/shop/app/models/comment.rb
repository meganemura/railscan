# frozen_string_literal: true

class Comment < ApplicationRecord
  belongs_to :commentable, polymorphic: true

  # The target can be a record of any model, so its methods are unknown.
  delegate_missing_to :commentable
end
