# frozen_string_literal: true
module RecordTail
  module_function

  def close(rows,seeds)
    state,proof = seeds
    reverse = Hash.new { |h,k| h[k] = [] }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name != :initialize && row[:types]&.last == "untyped"
      statements = row[:node].body
      next unless Prism::StatementsNode === statements
      call = statements.body.last
      next unless CountRegion.ordinary?(call) && !call.receiver
      callee = [owner,:return,call.name]
      seed = proof.find { _1[:key] == callee }
      next unless seed && seed[:sites].any? { |(path,start,_,_),*| path == row[:path] &&
        start.values_at("line","column") == [call.location.start_line,call.location.start_character_column] }
      nodes = [statements]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      next if nodes.any? do |n|
        [:return_node,:block_node,:begin_node,:lambda_node,:yield_node,:def_node,:break_node,:next_node].include?(n.type)
      end
      reverse[callee] << [[owner,:return,name],row.values_at(:path,:sha,:site),call.location.start_offset]
    end
    reverse.each do |callee,edges|
      edges.each do |key,source,site|
        next if state.key?(key)
        state[key] = state.fetch(callee)
        proof << {key:,source:,callee:,site:,requires:"unique final dispatch, no other normal exits; retain all key alternatives"}
      end
    end
    [state,proof]
  end
end
