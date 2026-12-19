# frozen_string_literal: true
module GroupFactory
  module_function

  # A normal first_or_initialize result is a persisted or an unsaved
  # instance of the relation's model. Neither case proves a non-nil id.
  def resolve(node,row,models,positions)
    return unless CountRegion.ordinary?(node) && node.name == :first_or_initialize && !node.arguments
    where = node.receiver
    return unless CountRegion.ordinary?(where) && where.name == :where && Prism::ConstantReadNode === where.receiver
    args = where.arguments&.arguments
    return unless args&.one? && Prism::KeywordHashNode === args.first && !args.first.elements.empty?
    name = where.receiver.name.to_s
    return unless models.one? { _1["name"] == name }
    relation = ConstructorBranches.hit(positions,row,where,"where","::#{name}.where")
    return unless relation
    factory = ConstructorBranches.hit(positions,row,node,"first_or_initialize","::ActiveRecord::Relation#first_or_initialize")
    return unless factory
    ["::#{name}",{model:name,relation:,factory:,requires:"standard relation and first_or_initialize, no STI override or custom construction, normal return only; revoke on boot or dispatch change"}]
  end
end
