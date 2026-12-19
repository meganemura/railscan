# frozen_string_literal: true

require_relative "constructor_union"
require_relative "constructor_array"

module JobConstructor
  module_function

  def implicit_model(call,rows,models)
    candidates = rows.select do |row|
      node = row[:node]
      row[:path] == call.path && row[:key][1] == :instance && models.include?(row[:key].first) &&
        node.location.start_line <= call.line && call.line <= node.location.end_line
    end
    return unless candidates.one?
    row = candidates.first
    nodes = [row[:node].body].compact
    sites = []
    nodes.each do |n|
      next if [Prism::BlockNode,Prism::LambdaNode,Prism::ClassNode,Prism::ModuleNode,Prism::DefNode,Prism::SingletonClassNode].any? { _1 === n }
      sites << n if Prism::CallNode === n && n.name == :new && n.location.start_line == call.line
      nodes.concat(n.compact_child_nodes)
    end
    return unless sites.one? && Prism::SelfNode === sites.first.arguments&.arguments&.first
    row[:key].first
  end

  def derive(rows,spaces,models,storage,calls,bodies,facts,index)
    state = {}
    evidence = []
    unknown = calls.select { _1.receiver && !_1.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/) }
    return [{},[{blocked:"unknown constructor receiver",calls:unknown.map(&:to_h)}]] unless unknown.empty?
    implicit = calls.select { !_1.receiver && _1.reached.empty? }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name == :initialize && row[:types]&.first == "untyped"
      group = spaces[owner.delete_prefix("::")]
      next unless group&.one?
      ns = group.first
      next unless ns["kind"] == "class" && !ns["superclass"] && ns["prepends"] == [] && ns["includes"] == []
      defs = ns.fetch("defined_methods")
      next if defs.any? { _1["singleton"] && _1["name"] == "new" }
      formal = row[:node].parameters&.requireds&.first
      next unless Prism::RequiredParameterNode === formal
      next unless defs.one? { _1["name"] == "initialize" && _1["parameters"].first == ["req",formal.name.to_s] }
      incoming = calls.select { _1.receiver_type == "singleton(#{owner})" || _1.reached.include?("#{owner}.new") }
      next unless incoming.size >= 2
      next if implicit.any? { |c| rows.any? { _1[:key].first == owner && _1[:path] == c.path } }
      origins = incoming.map do |call|
        next unless call.kind == "typed" && call.receiver_type == "singleton(#{owner})" &&
          call.reached == ["#{owner}.new"] && !call.spread && call.arguments.any?
        tag,t = call.arguments.first
        if tag == "self" && t == "self"
          implicit_model(call,rows,models)
        else
          ConstructorUnion.domain(t,models)
        end
      end
      evidence << {owner:,origins:,assumed_disjoint:implicit.map(&:to_h),calls:incoming.map(&:to_h),site:row[:site],sha:row[:sha],
        requires:"complete new inventory, implicit and dynamic constructors elsewhere disjoint, ordinary Class.new, standard model self, no hidden writers"}
      next unless (type = ConstructorUnion.join(origins))
      base = type.delete_suffix("?")
      state[[owner,:constructor,0]] = type
      body = row[:node].body
      next unless Prism::StatementsNode === body
      columns = {0=>base}
      if ENV["CTOR_ARRAY"] == "1" && row[:types][1] == "untyped" &&
          Prism::RequiredParameterNode === row[:node].parameters.requireds[1] &&
          (proof = ConstructorArray.column(incoming,1,rows,facts,index,models))
        columns[1] = state[[owner,:constructor,1]] = proof.first[:type]
        evidence.last[:array] = proof
      end
      columns.each do |i,base|
        next unless body.body.take(i).all? { Prism::InstanceVariableWriteNode === _1 && Prism::LocalVariableReadNode === _1.value }
        formal = row[:node].parameters.requireds.fetch(i)
        write = body.body[i]
        next unless Prism::InstanceVariableWriteNode === write && Prism::LocalVariableReadNode === write.value && write.value.name == formal.name
        field = write.name
        local = rows.select { _1[:key].first == owner && _1[:key][1] == :instance }
        next unless storage[[owner,:instance,field]].empty?
        next if defs.any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
        nodes = local.map { _1[:node] }
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        next unless nodes.select { |n| n.respond_to?(:name) && n.name == field && !(Prism::InstanceVariableReadNode === n) } == [write]
        state[[owner,:ivar,field]] = "(#{base})?"
        (evidence.last[:fields] ||= []) << {field:,write:write.location.start_offset,initial:"nil"}
        local.each do |m|
          next unless m[:types] == ["untyped"] && Prism::StatementsNode === m[:node].body
          expr = m[:node].body.body
          next unless expr.one? && Prism::InstanceVariableReadNode === expr.first && expr.first.name == field
          hits = bodies.select { _1.owner == owner && !_1.singleton && _1.name == m[:key].last.to_s && _1.path == m[:path] && _1.line == m[:site].first }
          next unless hits.one? && hits.first.body.to_s == "(#{base} | nil)"
          state[[owner,:return,m[:key].last]] = "(#{base})?"
        end
      end
    end
    [state,evidence]
  end
end
