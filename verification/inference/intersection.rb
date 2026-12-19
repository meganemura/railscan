# frozen_string_literal: true

module Intersection
  module_function

  # A successful QueryMethods#and! keeps the left receiver. A structural
  # incompatibility may raise. Never infer that this operation succeeds.
  def shape(tail)
    return unless CountRegion.ordinary?(tail) && tail.name == :and! && tail.arguments&.arguments&.one?
    union = tail.arguments.arguments.first
    return unless CountRegion.ordinary?(union) && union.name == :or && union.arguments&.arguments&.one?
    a,b = union.receiver,union.arguments.arguments.first
    return unless [a,b].all? { CountRegion.filter?(_1) && Prism::ConstantReadNode === _1.receiver }
    return unless a.receiver.name == b.receiver.name
    [a.receiver.name.to_s,a,b,union]
  end

  def proof(tail,models,boot,reached)
    name,a,b,union = shape(tail)
    return unless name && models.one? { _1["name"] == name }
    entries = boot["entries"].select { _1["name"] == name }
    return unless entries.one? && entries.first["where_owner"] == "ActiveRecord::Querying"
    return unless [a,b].all? { reached.call(_1,"::#{name}.where") } &&
      reached.call(union,"::#{name}::ActiveRecord_Relation#or")
    {origin:entries.first,sites:[a,b,union,tail].map { [_1.name,_1.location.start_offset] },
      requires:"standard joins! and and! preserve receiver on success; compatibility and success not assumed"}
  end
end
