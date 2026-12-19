# frozen_string_literal: true
module FieldExit
  module_function

  def solve(rows,spaces,updates,proof)
    rows.group_by { _1[:key].take(2) }.each do |(owner,kind),local|
      next unless kind == :instance
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && ns.first["prepends"].empty?
      local.each do |row|
        body = row[:node].body
        next unless row[:types] == ["untyped"] && Prism::StatementsNode === body && body.body.one?
        read = body.body.first
        next unless Prism::InstanceVariableReadNode === read
        field = [owner,:ivar,read.name]
        type = updates[field]
        next unless type&.end_with?("?")
        key = [owner,:return,row[:key].last]
        next if updates.key?(key)
        setter = "#{read.name.to_s.delete_prefix('@')}="
        next if ns.first["defined_methods"].any? { _1["name"] == setter }
        nodes = local.map { _1[:node] }
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        next if nodes.grep(Prism::CallNode).any? { [:instance_variable_set,:remove_instance_variable,:eval,:binding].include?(_1.name) }
        writes = nodes.select { _1.respond_to?(:name) && _1.name == read.name && !(Prism::InstanceVariableReadNode === _1) }
        next unless writes.one? && Prism::InstanceVariableWriteNode === writes.first
        updates[key] = type
        proof << {key:,field:,type:,site:read.location.start_offset,writer:writes.first.location.start_offset,
          sources:local.map { _1.values_at(:path,:sha) }.uniq,requires:"complete nullable storage proof, no hidden writers; reads before initialization remain nil"}
      end
    end
  end
end
