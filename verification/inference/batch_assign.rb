# frozen_string_literal: true
require_relative "batch_tuple"

module BatchAssign
  module_function

  # A write operand is not a global setter parameter or field type.
  # Preserve the nil arm as a distinct path: nil RHS pads every slot.
  def transfer(node,record)
    return unless Prism::MultiWriteNode === node && !node.rest && node.rights.empty?
    plan = BatchTuple.project(node.value,record) or return
    return unless plan[:slots].size == node.lefts.size
    writes = node.lefts.zip(plan[:slots]).map do |target,type|
      case target
      when Prism::CallTargetNode
        receiver = target.receiver
        return unless Prism::LocalVariableReadNode === receiver && !target.safe_navigation?
        [target.location.start_offset,receiver.name,target.name,type]
      when Prism::LocalVariableTargetNode
        [target.location.start_offset,nil,target.name,type]
      else
        return
      end
    end
    return if writes.map { _1[1,2] }.uniq.size != writes.size
    plan.merge(writes:,absent:Array.new(writes.size,"nil"),source:Digest::SHA256.hexdigest(node.slice),
      verified:false,requires:"fresh record and standard Hash#values_at, exact array destructuring, each write only if reached")
  end
end
