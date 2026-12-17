# frozen_string_literal: true

module RailsFacts
  module KeywordArrays
    def keyword_array(node,path,nodes)
      read = node.receiver
      return unless node.name == :count && !node.arguments && !node.block &&
        Prism::LocalVariableReadNode === read && read.depth.zero?
      owner = contexts[node].grep(Prism::ModuleNode).min_by { _1.location.length }
      owner ||= contexts[node].grep(Prism::ClassNode).min_by { _1.location.length }
      fn = contexts[node].grep(Prism::DefNode).min_by { _1.location.length }
      return unless owner && fn && !fn.receiver && owner.body.body.include?(fn)
      visibility = owner.body.body.take_while { _1 != fn }.grep(Prism::CallNode).reverse.find do |c|
        !c.receiver && !c.arguments && %i[private protected public].include?(c.name)
      end
      return unless visibility&.name == :private
      return unless fn.parameters&.keywords&.any? { Prism::RequiredKeywordParameterNode === _1 && _1.name == read.name }
      return unless single_binding(nodes,fn,read.name).empty?
      calls = nodes.grep(Prism::CallNode).select { _1.name == fn.name }
      return if calls.empty?
      evidence = calls.map do |call|
        return if call.receiver || !call.arguments || call.block
        args = call.arguments.arguments
        return unless args.one? && Prism::KeywordHashNode === args.first
        pairs = args.first.elements
        return unless pairs.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
        matches = pairs.select { literal(_1.key) == read.name.to_s }
        return unless matches.one?
        ref = matches.first.value
        return unless Prism::LocalVariableReadNode === ref
        enclosing = nodes.select { _1.location.start_offset <= call.location.start_offset && _1.location.end_offset >= call.location.end_offset }
        caller_def = enclosing.grep(Prism::DefNode).min_by { _1.location.length }
        return unless caller_def && owner.body.body.include?(caller_def) && !caller_def.receiver
        writes = single_binding(nodes,caller_def,ref.name)
        return unless writes.one?
        write = writes.first
        statements = enclosing.grep(Prism::StatementsNode).min_by { _1.location.length }
        return unless statements&.body&.include?(write) && Prism::LocalVariableWriteNode === write &&
          Prism::ArrayNode === write.value && write.depth == ref.depth && write.location.end_offset < call.location.start_offset
        {assignment: site(path,write), argument: site(path,call), literal: write.value.slice}
      end
      {type: "::Integer", rule: :private_array_keyword, definition: site(path,fn), parameter: read.name,
       evidence:, assumes: "only observed private calls, stable lexical bindings and Array#count"}
    end

    def single_binding(nodes,fn,name)
      nodes.select do |n|
        n.location.start_offset > fn.location.start_offset && n.location.end_offset <= fn.location.end_offset &&
          n.type.to_s.start_with?("local_variable_") && n.type != :local_variable_read_node && n.name == name
      end
    end
  end
end
