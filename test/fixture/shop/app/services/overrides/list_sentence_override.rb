# frozen_string_literal: true

# A list as one line of text, mixed into Array, a class that takes a type
# parameter.
module ListSentence
  def to_list_line
    join(", ")
  end
end

Array.include ListSentence
