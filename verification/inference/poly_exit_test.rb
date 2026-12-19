# frozen_string_literal: true
require_relative "poly_exit"
src = <<~CODE
  class Parent
    delegated_type :item, types: Shared::TYPES
    delegate :text, to: :item
  end
  module Shared
    TYPES = %w[One Two]
    def text
      nil
    end
  end
CODE
check = ->(s) { PolyExit.targets(*Prism.parse(s).value.statements.body) }
raise unless check.call(src) == ["text","item",%w[One Two]]
["to: :other","to: :item, prefix: true","to: :item, allow_nil: true"].each do |option|
  raise if check.call(src.sub("to: :item",option))
end
raise if check.call(src.sub("Shared::","Other::"))
raise if check.call(src.sub("%w[One Two]","[opaque]"))
raise if check.call(src.sub("Shared::TYPES","Shared::TYPES, **options"))
