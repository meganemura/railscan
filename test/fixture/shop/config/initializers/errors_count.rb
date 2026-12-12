# frozen_string_literal: true

# A method the shop defines on a class of Active Model once it loads, in a
# file that no checked code path holds.
ActiveSupport.on_load(:active_record) do
  ActiveModel::Errors.class_eval do
    def count_text
      "#{count} errors"
    end
  end
end
