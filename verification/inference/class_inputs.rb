# frozen_string_literal: true
require_relative "result_graph"
require_relative "guard_dispatch"

module ClassInputs
  module_function

  def source(row,call,arg,models,positions)
    owner,kind,name = row[:key]
    body = row[:node].body
    return unless Prism::StatementsNode === body
    if body.body.include?(call)
      return [:seed,"::String"] if Prism::StringNode === arg
      return [:seed,owner] if Prism::SelfNode === arg && kind == :instance && models.include?(owner)
      if Prism::LocalVariableReadNode === arg && (kind == :singleton || name == :perform)
        formal = row[:node].parameters&.requireds || []
        i = formal.index { Prism::RequiredParameterNode === _1 && _1.name == arg.name }
        tree = [body]
        tree.each { tree.concat(_1.compact_child_nodes) }
        return if tree.any? { _1.respond_to?(:name) && _1.name == arg.name && !(Prism::LocalVariableReadNode === _1) }
        return [:job,[owner,:arg,i]] if i && kind == :instance
        return [:dep,[owner,:class_arg,[name,i]]] if i
      end
      return
    end
    each = body.body.find { Prism::CallNode === _1 && Prism::BlockNode === _1.block && _1.block.body&.body == [call] }
    return unless each && each.name == :find_each && !each.arguments && !each.safe_navigation?
    return [:seed,"::String"] if Prism::StringNode === arg
    params = each.block.parameters
    return unless Prism::BlockParametersNode === params && params.locals.empty? && params.parameters&.compact_child_nodes&.one?
    p = params.parameters.requireds.first
    return unless Prism::RequiredParameterNode === p && Prism::LocalVariableReadNode === arg && arg.depth.zero? && arg.name == p.name
    hits = models.select { ArrayReader.reached?(positions,row[:path],each,"#{_1}::ActiveRecord_Relation#find_each") }
    [:seed,hits.first] if hits.one?
  end
end

module ClassInputs
  module_function
  def solve(rows,models,positions,updates,proof,delivery={})
    targets = rows.select { |r| r[:key][1] == :singleton && r[:member] && !r[:params].empty? &&
      r[:node].parameters.requireds.size == r[:params].size && r[:node].parameters.requireds.all? { Prism::RequiredParameterNode === _1 } }
    names = targets.map { _1[:key].last }
    calls = Hash.new { |h,k| h[k] = [] }
    rows.each do |row|
      tree = [row[:node]]
      tree.each { tree.concat(_1.compact_child_nodes) }
      tree.grep(Prism::CallNode).each { |op| calls[op.name] << [row,op] if names.include?(op.name) }
    end
    graph = {}
    sites = {}
    targets.each do |target|
      owner,_,name = target[:key]
      incoming = calls[name]
      hits = positions.select { _1.first.last == name.to_s }
      next if incoming.empty? || hits.size != incoming.size
      if ENV["DISJOINT_INPUTS"] == "1"
        # Require a bijection before separating unrelated singleton owners.
        key_for = ->(row,op) { [row[:path],op.location.start_line,op.location.start_character_column] }
        by_site = hits.group_by { |(path,start,*),*| [path,start["line"],start["column"]] }
        next unless incoming.map { key_for.call(*_1) }.uniq.size == hits.size
        other,remaining = incoming.partition do |row,op|
          matches = by_site.fetch(key_for.call(row,op),[])
          next false unless matches.one?
          _,status,decls,_ = matches.first
          if ENV["GUARD_DISPATCH"] == "1" && (guard = GuardDispatch.exclude(row,op,matches.first,models,rows))
            proof << {excluded_from:[owner,name],dispatch:matches.first,source:row.values_at(:path,:sha,:site),guard:}
            next true
          end
          next false unless status == "typed" && decls&.one? && decls.first != "#{owner}.#{name}"
          alternative = decls.first.delete_suffix(".#{name}")
          next false unless alternative != decls.first && targets.one? { _1[:key] == [alternative,:singleton,name] }
          proof << {excluded_from:[owner,name],dispatch:matches.first,source:row.values_at(:path,:sha,:site),
            requires:"unique alternative singleton dispatch; withdraw if the receiver set changes"}
          true
        end
        incoming = remaining
        next if incoming.empty?
      end
      next unless incoming.all? { |row,op| CountRegion.ordinary?(op) && op.arguments&.arguments&.size == target[:params].size &&
        op.arguments.arguments.none? { Prism::SplatNode === _1 } &&
        ArrayReader.reached?(positions,row[:path],op,"#{owner}.#{name}") }
      target[:params].each_index do |i|
        next unless target[:types][i] == "untyped"
        key = [owner,:class_arg,[name,i]]
        inputs = incoming.map do |row,op|
          src = source(row,op,op.arguments.arguments[i],models,positions)
          [row[:path],row[:sha],op.location.start_offset,src]
        end
        sites[key] = inputs
        eq = Inference::Equation.new([],[],[])
        inputs.each do |path,_,offset,src|
          case src&.first
          when :seed then eq.values << src.last
          when :dep then eq.dependencies << src.last
          when :job
            type = delivery[src.last]
            if type && models.include?(type)
              updates[src.last] = type
              eq.values << type
            else
              eq.gaps << [path,offset]
            end
          else eq.gaps << [path,offset]
          end
        end
        graph[key] = eq
      end
    end
    Inference::ResultGraph.new(graph).solve.each do |key,result|
      updates[key] = result.values.to_a.sort.join(" | ") if result.settled?
    end
    proof << {class_inputs:sites.to_a,requires:"complete singleton caller coverage including public calls, no hidden entry or dynamic mutation; normal Relation#find_each"}
  end
end
