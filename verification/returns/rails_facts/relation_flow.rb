# frozen_string_literal: true

module RailsFacts
  module RelationFlow
    # A local relation can change in place. All uses up to dup must preserve
    # the outer grouping, including uses in conditionals and loop bodies.
    def duplicated_count(node,owner)
      copy = node.receiver
      return unless Prism::CallNode === copy && copy.name == :dup && !copy.arguments && !copy.block
      local = copy.receiver
      return unless Prism::LocalVariableReadNode === local && local.depth.zero?
      fn = catalog.contexts[node].grep(Prism::DefNode).min_by { _1.location.length }
      return unless fn && Prism::StatementsNode === fn.body
      nodes = [fn.body]
      parents = {}
      nodes.each do |n|
        n.compact_child_nodes.each { |child| parents[child] = n; nodes << child }
      end
      uses = nodes.select do |n|
        n.location.start_offset < local.location.start_offset &&
          n.type.to_s.start_with?("local_variable_") && n.name == local.name
      end.sort_by { _1.location.start_offset }
      first = uses.shift
      return unless Prism::LocalVariableWriteNode === first && parents[first] == fn.body &&
        first.location.end_offset < local.location.start_offset
      state = resolve(first.value,owner)
      return unless state && state.last == []
      proof = [first.slice]
      uses.each do |use|
        if Prism::LocalVariableWriteNode === use
          return unless resolve(use.value,owner,{local.name => state}) == state
          proof << use.slice
          next
        end
        return unless Prism::LocalVariableReadNode === use
        current = use
        while Prism::CallNode === (call = parents[current]) && call.receiver == current
          return if call.block || call.safe_navigation?
          case call.name
          when :where!, :joins!
            return unless call.arguments
          when :merge!, :and!
            args = call.arguments&.arguments
            return unless args&.one? && resolve(args.first,owner)&.last == []
          else
            return unless Prism::LocalVariableWriteNode === parents[call] && parents[call].name == local.name &&
              resolve(call,owner,{local.name => state}) == state
          end
          current = call
        end
        return if current == use
        parent = parents[current]
        return unless Prism::StatementsNode === parent || (Prism::LocalVariableWriteNode === parent && parent.name == local.name)
        proof << current.slice
      end
      {model: state.first, keys: [], type: "::Integer", rule: :outer_relation, proof: proof.uniq,
       assumes: "standard relation mutation and dup, no hidden aliases, no outer grouping in raw SQL"}
    end
  end
end
