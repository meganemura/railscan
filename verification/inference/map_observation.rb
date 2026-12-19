# frozen_string_literal: true
require_relative "spine_exits"
require_relative "map_forward"

module MapObservation
  module_function

  # Every syntactic read must be accounted for. A copied local can
  # outlive a rebinding of the first local. Never follow it out of scope.
  def trace(cls,reader)
    nodes = SpineExits.subtree(cls)
    reads = nodes.grep(Prism::CallNode).select { _1.name == reader }
    return if reads.empty?
    return if nodes.grep(Prism::CallNode).any? { %i[send public_send __send__ method public_method binding eval alias_method].include?(_1.name) }
    return if nodes.any? { _1.type == :alias_method_node }
    consumed = []
    observations = []
    cls.body.body.grep(Prism::DefNode).each do |fn|
      next unless Prism::StatementsNode === fn.body && !fn.receiver
      locals = {}
      statements = fn.body.body
      statements.each_with_index do |stmt,i|
        assignment = Prism::LocalVariableWriteNode === stmt
        target = assignment ? stmt.value : stmt
        mapped = Prism::CallNode === target && target.name == :map && !target.arguments && target.block && !target.safe_navigation?
        edge = mapped ? nil : MapForward.resolve(cls,nodes,target)
        value = edge ? target.arguments.arguments.first : (mapped ? target.receiver : target)
        source = if RelationSpine.ordinary?(value) && value.name == reader && !value.receiver && !value.arguments
          consumed << value
          [value.message_loc.start_offset]
        elsif Prism::LocalVariableReadNode === value
          locals[value.name]
        end
        if locals.any?
          part = SpineExits.subtree(stmt)
          uses = part.grep(Prism::LocalVariableReadNode).select { locals.key?(_1.name) }
          return if uses.any? { !_1.equal?(value) }
          return if part.any? do |node|
            !node.equal?(stmt) && node.type.to_s.start_with?("local_variable_") &&
              !(Prism::LocalVariableReadNode === node) && locals.key?(node.name)
          end
          return if !assignment && !mapped && !edge && !(Prism::NilNode === stmt)
        end
        if source && edge
          return unless !assignment && i == statements.size-1
          map = edge.fetch(:map)
          observations << {method:fn.name,site:map.message_loc.start_offset,chain:source+[edge[:at]],call:map,
            forward:edge.except(:map),terminal:true}
        elsif source && mapped
          observations << {method:fn.name,site:target.message_loc.start_offset,chain:source,call:target,terminal:!assignment && i == statements.size-1}
        elsif source && assignment && i < statements.size-1
          locals[stmt.name] = source + [stmt.location.start_offset]
          next
        elsif source
          return
        end
        locals.delete(stmt.name) if assignment
      end
    end
    return unless reads.map(&:object_id).sort == consumed.map(&:object_id).sort && observations.any?
    observations
  end
end
