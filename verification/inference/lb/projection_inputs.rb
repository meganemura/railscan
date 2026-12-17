# frozen_string_literal: true
module ProjectionInputs
  module_function
  def projected(expr,models,path,positions)
    return unless Prism::CallNode === expr && expr.name == :select && !expr.block && !expr.safe_navigation?
    args = expr.arguments&.arguments
    return unless args && args.all? { Prism::SymbolNode === _1 }
    keys = args.map(&:unescaped)
    loc = expr.location
    hits = positions.select do |(file,a,b,name),kind,_,_|
      file == path && name == "select" && kind == "typed" &&
        a.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
        b.values_at("line","column") == [loc.end_line,loc.end_character_column]
    end
    return unless hits.one?
    _,_,declarations,type = hits.first
    model = models.find { type == "::#{_1['name']}::ActiveRecord_Relation" }
    return unless model && declarations == ["#{type}#select"]
    return unless (keys-model["attributes"].map { _1["name"] }).empty?
    {type:,keys:,hit:hits.first,model:model["name"],expr:expr.slice}
  end

  def keywords(node,prior)
    return unless node.arguments&.arguments&.one?
    kw = node.arguments.arguments.first
    return unless Prism::KeywordHashNode === kw
    entries = {}
    kw.elements.each do |pair|
      if Prism::AssocSplatNode === pair
        ref = pair.value
        return unless Prism::LocalVariableReadNode === ref && Prism::LocalVariableWriteNode === prior &&
          prior.name == ref.name && Prism::HashNode === prior.value
        pairs = prior.value.elements
      else
        pairs = [pair]
      end
      pairs.each do |p|
        return unless Prism::AssocNode === p && Prism::SymbolNode === p.key
        name = p.key.unescaped.to_sym
        return if entries.key?(name)
        entries[name] = p.value
      end
    end
    entries
  end
end

module ProjectionInputs
  module_function
  def solve(rows,spaces,models,positions,bodies)
    state = {}
    proof = []
    rows.each do |source|
      owner,kind,name = source[:key]
      next unless kind == :instance && name == :initialize && Prism::StatementsNode === source[:node].body
      statements = source[:node].body.body
      send = statements.last
      next unless Prism::CallNode === send && !send.receiver && !send.block
      args = keywords(send,statements[-2])
      next unless args && args.values.all? { Prism::LocalVariableReadNode === _1 }
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      target = local.find { _1[:key].last == send.name }
      next unless target && target[:member] && target[:node].parameters&.compact_child_nodes&.all? { Prism::RequiredKeywordParameterNode === _1 }
      signature = target[:member].overloads.first.method_type.type
      next unless signature.required_keywords.keys.sort == args.keys.sort
      group = spaces[owner.delete_prefix("::")]
      next unless group&.one?
      definitions = group.first["defined_methods"].select { !_1["singleton"] && _1["name"] == send.name.to_s }
      next unless definitions.one?
      nodes = local.map { _1[:node] }
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      closed = definitions.first["visibility"] == "private" && group.first["prepends"] == [] &&
        nodes.grep(Prism::CallNode).select { _1.name == send.name } == [send] &&
        positions.none? { |(file,start,*),_,ds,_| Array(ds).include?("#{owner}##{send.name}") &&
          [file,start["line"]] != [source[:path],send.location.start_line] }
      args.each do |key,ref|
        assignments = statements.grep(Prism::LocalVariableWriteNode).select { _1.name == ref.name }
        next unless assignments.one?
        assign = assignments.first
        nodes = [source[:node]]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        writes = nodes.select { _1.class.name.include?("LocalVariable") && !(Prism::LocalVariableReadNode === _1) && _1.respond_to?(:name) && _1.name == ref.name }
        next unless writes == [assign]
        fact = projected(assign.value,models,source[:path],positions)
        next unless fact
        proof << fact.merge(owner:,method:send.name,key:,path:source[:path],sha:source[:sha],line:send.location.start_line,
          body:send.slice,closed:,requires:"standard select on normal exit, unchanged query, no hidden private dispatch, explicit literal keys")
        next unless closed && signature.required_keywords.fetch(key).type.to_s == "untyped"
        state[[owner,:projection,[send.name,key]]] = fact[:type]
      end
    end
    propagate(rows,spaces,positions,bodies,state,proof) if ENV["PROJECT_YIELD"] == "1"
    [state,proof]
  end
end

module ProjectionInputs
  module_function
  # Only project a leaf result when the column is part of this SELECT.
  def propagate(rows,spaces,positions,bodies,state,proof)
    proof.each do |fact|
      owner,name,key = fact.values_at(:owner,:method,:key)
      next unless state[[owner,:projection,[name,key]]]
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      row = local.find { _1[:key].last == name }
      body = row[:node].body
      next unless Prism::StatementsNode === body
      nodes = [body]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      next if nodes.any? { |n| n.class.name.include?("LocalVariable") && !(Prism::LocalVariableReadNode === n) && n.respond_to?(:name) && n.name == key }
      tail = body.body.last
      if Prism::LocalVariableReadNode === tail && tail.name == key && row[:types].last == "untyped" &&
          body.body.all? { |n| Prism::LocalVariableReadNode === n || (Prism::CallNode === n && n.name == :each && !n.arguments && Prism::LocalVariableReadNode === n.receiver && Prism::BlockNode === n.block && ArrayReader.block_site(row,n)) }
        state[[owner,:return,name]] = fact[:type]
      end
      body.body.each do |call|
        next unless Prism::CallNode === call && call.name == :each && !call.arguments && Prism::BlockNode === call.block
        next unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name == key
        site = ArrayReader.block_site(row,call)
        next unless site
        inputs,edges = JobForward.solve(owner,local,spaces.fetch(owner.delete_prefix("::")).first,positions,"::#{fact[:model]}",entry:site)
        (fact[:yields] ||= []) << {site:,inputs:,edges:}
        inputs.each do |helper,t|
          state[[owner,:forward,helper]] = t
          m = local.find { _1[:key].last == helper }
          next unless m[:types].last == "untyped" && Prism::StatementsNode === m[:node].body && m[:node].body.body.one?
          expr = m[:node].body.body.first
          next unless Prism::CallNode === expr && !expr.block && !expr.arguments && !expr.safe_navigation? &&
            Prism::LocalVariableReadNode === expr.receiver && expr.receiver.name == m[:node].parameters.requireds.first.name &&
            fact[:keys].include?(expr.name.to_s)
          hits = bodies.select { _1.owner == owner && !_1.singleton && _1.name == helper.to_s && _1.path == m[:path] && _1.line == m[:site].first }
          next unless hits.one? && hits.first.returns.empty?
          value = hits.first.body.to_s
          next unless Inventory.concrete?(value) && value.match?(/\A(?:bool|::[\w:]+|\("[a-z_]+"(?: \| "[a-z_]+")+\))\z/)
          state[[owner,:return,helper]] = value
          fact[:yields].last[:result] = hits.first.to_h
        end
      end
    end
  end
end
