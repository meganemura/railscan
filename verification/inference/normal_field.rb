# frozen_string_literal: true
require_relative "receiver_transform"

module NormalField
  module_function

  # Follow only the first evaluated operand. Stop before any dispatch,
  # arguments, conditionally evaluated code or intervening statement.
  def immediate(node)
    case node
    when Prism::InstanceVariableReadNode then node
    when Prism::IfNode, Prism::UnlessNode then immediate(node.predicate)
    when Prism::AndNode, Prism::OrNode then immediate(node.left)
    when Prism::CallNode then immediate(node.receiver)
    end
  end

  def solve(source, entry, sites, api, digest:, closed:)
    return unless closed && digest == Digest::SHA256.hexdigest(source)
    root = Prism.parse(source)
    return unless root.success? && root.value.statements.body.one?
    owner = root.value.statements.body.first
    return unless Prism::ClassNode === owner && Prism::StatementsNode === owner.body
    methods = owner.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless methods.map(&:name).uniq.size == methods.size
    defs = methods.to_h { |m| [m.name,m] }
    fn = defs[entry] or return
    proof = NormalInputs.derive(fn,sites) or return
    write = fn.body.body[1]
    return unless Prism::InstanceVariableWriteNode === write
    tables = {}
    types = proof[:rows].flat_map { _1[:types] }.uniq
    proof[:calls].each do |site|
      target = defs[site.first] or return
      tables[site] = ReceiverTransform.specialize(target,types,api)
      partial = NormalInputs.propagate(proof,tables)
      return unless partial[:steps].size == tables.size
      types = partial[:steps].last[:rules].values.flat_map { _1[:outputs] }.uniq
      return if types.empty?
    end
    result = NormalInputs.propagate(proof,tables)
    return unless result[:normal]
    nodes = [owner]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    refs = nodes.select { |n| n.type.to_s.start_with?("instance_variable_") && n.name == write.name }
    reads, writes = refs.partition { |n| Prism::InstanceVariableReadNode === n }
    field = if writes == [write]
      (types+["nil"]).uniq.join(" | ")
    end
    first = immediate(fn.body.body[2])
    values = reads.to_h do |read|
      value = first.equal?(read) ? result[:normal] : field
      [read.location.start_offset,value]
    end
    result.merge(source:Digest::SHA256.hexdigest(source),field:,name:write.name,
      position:write.location.start_offset,reads:values,
      requires:"closed direct instance dispatch, complete API results and field writes including hosts, no reflective or concurrent changes, no tracing hooks")
  end
end
