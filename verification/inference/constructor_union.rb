# frozen_string_literal: true

# Join only the same model with its optional form. nil in the evidence
# array means missing information and must never be read as Ruby NilClass.
module ConstructorUnion
  module_function
  def domain(t,models)
    return t if models.include?(t)
    return unless t && ENV["CTOR_OPTIONAL"] == "1"
    model = models.find { |m| ["#{m}?","(#{m} | nil)","(nil | #{m})"].include?(t) }
    "#{model}?" if model
  end

  def join(types)
    return if types.empty? || types.include?(nil)
    return types.first if types.uniq.size == 1
    return unless ENV["CTOR_OPTIONAL"] == "1"
    names = types.map { _1.delete_suffix("?") }.uniq
    "#{names.first}?" if names.size == 1
  end
end
