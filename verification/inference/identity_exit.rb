# frozen_string_literal: true
module IdentityExit
  module_function

  def same?(node,name)
    Prism::LocalVariableReadNode === node && node.name == name && node.depth.zero?
  end

  def exits(node)
    return unless Prism::StatementsNode === node.body
    args = node.parameters&.compact_child_nodes
    return unless args&.one? && Prism::RequiredParameterNode === args.first
    name = args.first.name
    return unless same?(node.body.body.last,name)
    nodes = [node.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? do |n|
      (n.respond_to?(:name) && n.name == name && !(Prism::LocalVariableReadNode === n)) ||
        [Prism::DefNode,Prism::BlockNode,Prism::LambdaNode,Prism::EnsureNode,Prism::YieldNode].any? { _1 === n } ||
        (Prism::CallNode === n && [:binding,:eval,:local_variable_set].include?(n.name))
    end
    returns = nodes.grep(Prism::ReturnNode)
    returns.each do |ret|
      values = ret.arguments&.arguments
      return unless values&.one?
      next if same?(values.first,name)
      return unless Prism::NilNode === values.first && nodes.grep(Prism::IfNode).any? do |branch|
        test = branch.predicate
        branch.statements&.body == [ret] && Prism::CallNode === test && test.name == :nil? &&
          !test.arguments && !test.block && !test.safe_navigation? && same?(test.receiver,name)
      end
    end
    [*returns,node.body.body.last].map { [_1.location.start_offset,_1.slice] }
  end

  def solve(rows)
    updates = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless row[:types] == ["untyped","untyped"] && kind == :instance && name != :initialize
      mt = row[:member].overloads.first.method_type
      next unless mt.type_params.empty? && mt.type.required_positionals.one?
      next unless (sites = exits(row[:node]))
      updates[[owner,:identity,name]] = "IdentityInput"
      proof << {owner:,name:,sites:,source:row.values_at(:path,:sha,:site),
        requires:"normal returns only, no binding mutation, standard nil?; no assumed caller closure"}
    end
    [updates,proof]
  end
end

module IdentityExit
  module_function

  def project(rows,positions)
    _,proof = solve(rows)
    updates = {}
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && row[:types]&.last == "untyped"
      b = row[:node].body
      next unless Prism::StatementsNode === b && b.body.one?
      call = b.body.first
      next unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      witness = proof.find { _1[:owner] == owner && _1[:name] == call.name }
      next unless witness && ArrayReader.reached?(positions,row[:path],call,"#{owner}##{call.name}")
      arg = call.arguments.arguments.first
      next unless Prism::CallNode === arg && !arg.breadth_first_search { |n| Prism::ReturnNode === n || Prism::BlockNode === n }
      loc = arg.location
      hits = positions.select do |(path,start,finish,method),kind,decls,type|
        path == row[:path] && kind == "typed" && decls&.one? && method == arg.name.to_s &&
          start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
          finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
      end
      next unless hits.one?
      t = hits.first.last
      next unless t&.match?(/\A(?:::[:\w]+|\(::[:\w]+ \| nil\))\z/) && RBS::Parser.parse_type(t)
      updates[[owner,:return,name]] = t
      (witness[:applications] ||= []) << {name:,source:row.values_at(:path,:sha,:site),arg:hits.first}
    end
    [updates,proof]
  end
end

module IdentityExit
  module_function

  def contextual(rows,positions)
    updates,proof = project(rows,positions)
    proof.each do |w|
      owner,name = w.values_at(:owner,:name)
      apps = w[:applications]
      next unless apps
      sites = positions.select { _1.first.last == name.to_s }
      next unless sites.size == apps.size && sites.all? { |_,kind,decls,_| kind == "typed" && decls == ["#{owner}##{name}"] }
      types = apps.map { _1[:arg].last }.uniq
      bases = types.map { _1.delete_prefix("(").delete_suffix(" | nil)") }.uniq
      next unless bases.one?
      type = types.find { _1.start_with?("(") } || bases.first
      updates[[owner,:positional,[name,0]]] = type
      updates[[owner,:return,name]] = type
      if ENV["HOLD_NARROW"] == "1"
        apps.each do |app|
          next if app[:arg].last == type
          app[:held] = updates.delete([owner,:return,app[:name]])
        end
      end
      if ENV["GENERIC_IDENTITY"] == "1"
        updates[[owner,:domain,name]] = type
        updates[[owner,:positional,[name,0]]] = updates[[owner,:return,name]] = "Input"
      end
      w.merge!(sites_in:sites,domain:type,closure:"all callers including external and dynamic covered; no alternate dispatch; recompute on source, contract or receiver changes")
    end
    [updates,proof]
  end
end
