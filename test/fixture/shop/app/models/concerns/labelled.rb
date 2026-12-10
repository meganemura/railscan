# frozen_string_literal: true

# A record with a label to show: the concern that customers and coupons share.
module Labelled
  extend ActiveSupport::Concern

  included do
    scope :newest_first, -> { order(id: :desc) }
  end

  class_methods do
    def label_prefix = model_name.human
  end

  def label = "#{self.class.label_prefix} #{id}"
end
