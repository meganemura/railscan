# frozen_string_literal: true
require_relative "concern_delegate"
src = "module A; included do; delegate :size, to: :item; end; end"
raise unless ConcernDelegate.parse(src).take(3) == %w[A size item]
[", prefix: true",", allow_nil: true","; delegate :f, to: :g"].each do |suffix|
  raise if ConcernDelegate.parse(src.sub(":item",":item"+suffix))
end
raise unless ConcernDelegate.join([["::Money"],["::Money?"]]) == "::Money?"
raise if ConcernDelegate.join([["::Money"],["untyped"]])
raise if ConcernDelegate.join([["::Money","nil"],["::Money?"]])
raise if ConcernDelegate.join([["::Money"],["::Currency?"]])
