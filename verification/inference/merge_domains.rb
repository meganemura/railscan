# frozen_string_literal: true
module MergeDomains
  module_function

  # Do not replace a previous signature or pick the more specific spelling.
  # If a group conflicts, keep its dependent outputs out as well.
  def add(state,evidence,alternative,label)
    values,origins = alternative
    conflicts = values.keys.select { state.key?(_1) && state[_1] != values[_1] }
    evidence << {group:label,claims:values.to_a,conflicts:,origins:}
    state.merge!(values) if conflicts.empty?
  end
end
