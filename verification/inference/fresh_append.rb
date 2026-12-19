# frozen_string_literal: true
require "prism"
require "digest"

# Interpret a closed chain of expression bodies once per calling context.
# Only an unaliased array literal can reach a destructive operation.
module FreshAppend
  module_function

  ATOMS = {integer_node:"::Integer",string_node:"::String",symbol_node:"::Symbol",
           float_node:"::Float",nil_node:"nil",true_node:"true",false_node:"false"}.freeze

  def solve(source, generic: false)
    parsed = Prism.parse(source)
    return {} unless parsed.success? && parsed.value.statements.body.one?
    host = parsed.value.statements.body.first
    return {} unless Prism::ClassNode === host && !host.superclass && Prism::StatementsNode === host.body
    members = host.body.body.reject { Prism::CallNode === _1 && _1.slice == "private" }
    return {} unless members.all? { Prism::DefNode === _1 && !_1.receiver }
    defs = members.to_h { [_1.name, _1] }
    return {} unless defs.size == members.size
    digest = Digest::SHA256.hexdigest(source)
    defs.each_with_object({}) do |(name,fn),results|
      args = []
      if fn.parameters
        next unless generic && fn.parameters.compact_child_nodes == fn.parameters.requireds &&
          fn.parameters.requireds.all?(Prism::RequiredParameterNode)
        args = fn.parameters.requireds.each_index.map { "Value#{_1}" }
      end
      trace = []
      result = catch(:hold) { apply(defs,fn,args,{},[],trace) }
      next unless result && trace.any? { _1[:append] }
      type = if Array === result
               atoms = result.uniq
               "::Array[#{atoms.size == 1 ? atoms.first : "(#{atoms.join(" | ")})"}]"
             else
               result
             end
      results[name] = {type:,result:,args:,trace:,digest:,owner:host.constant_path.slice,
        assumptions:"Stable dispatch, standard Array, no escape before return, ordinary private, no refinements"}
    end
  end

  def apply(defs,fn,args,keywords,stack,trace)
    throw :hold if !fn || stack.include?(fn.name) || trace.size >= 128
    throw :hold unless Prism::StatementsNode === fn.body && fn.body.body.one?
    params = fn.parameters
    required = params&.requireds || []
    named = params&.keywords || []
    throw :hold unless required.all?(Prism::RequiredParameterNode) && named.all?(Prism::RequiredKeywordParameterNode)
    throw :hold if params && params.compact_child_nodes != required + named
    throw :hold unless args.size == required.size && keywords.keys.sort == named.map(&:name).sort
    env = required.map(&:name).zip(args).to_h.merge(keywords)
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    reads = nodes.grep(Prism::LocalVariableReadNode).map(&:name).tally
    throw :hold if env.any? { |key,value| Array === value && reads.fetch(key,0) > 1 }
    trace << {method:fn.name,offset:fn.location.start_offset,env:}
    evaluate(defs,fn.body.body.first,env,stack+[fn.name],trace)
  end

  def evaluate(defs,node,env,stack,trace)
    return ATOMS[node.type] if ATOMS.key?(node.type)
    return env.fetch(node.name) { throw :hold } if Prism::LocalVariableReadNode === node
    if Prism::ArrayNode === node
      return node.elements.map { ATOMS.fetch(_1.type) { throw :hold } }
    end
    throw :hold unless Prism::CallNode === node && !node.block && !node.safe_navigation? && !node.attribute_write?
    eval_arg = ->(expr) { evaluate(defs,expr,env,stack,trace) }
    args = node.arguments&.arguments || []
    if node.receiver && !(Prism::SelfNode === node.receiver)
      list = eval_arg.call(node.receiver)
      throw :hold unless Array === list
      case node.name
      when :<<, :push, :append
        throw :hold unless args.one?
        atom = eval_arg.call(args.first)
        throw :hold unless String === atom
        trace << {append:node.name,offset:node.location.start_offset,before:list,atom:}
        return list + [atom]
      when :last, :first
        throw :hold unless args.empty?
        trace << {read:node.name,offset:node.location.start_offset}
        return (node.name == :last ? list.last : list.first) || "nil"
      end
      throw :hold
    end
    keywords = {}
    if Prism::KeywordHashNode === args.last
      args.last.elements.each do |pair|
        throw :hold unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        key = pair.key.unescaped.to_sym
        throw :hold if keywords.key?(key)
        keywords[key] = eval_arg.call(pair.value)
      end
      args = args.take(args.size-1)
    end
    apply(defs,defs[node.name],args.map(&eval_arg),keywords,stack,trace)
  end
end

module FreshAppend
  # Conditional on a closed private entry and all arrays being fresh.
  # Reject other possible calls, even when absent from the proof traces.
  def self.effect(source, proofs)
    ast = Prism.parse(source)
    return if !ast.success? || proofs.empty?
    host = ast.value.statements.body.first
    members = host.body.body
    marker = members.index { _1.slice == "private" } or return
    candidates = members.drop(marker+1).grep(Prism::DefNode).select do |fn|
      ps = fn.parameters
      ps && ps.keywords.size == 2 && ps.compact_child_nodes == ps.keywords &&
        ps.keywords.all?(Prism::RequiredKeywordParameterNode)
    end
    return unless candidates.one?
    fn = candidates.first
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    send = fn.body.body.first
    return unless Prism::CallNode === send && [:<<,:push,:append].include?(send.name) &&
      !send.block && !send.safe_navigation? && send.arguments&.arguments&.one?
    list,item = send.receiver,send.arguments.arguments.first
    return unless [list,item].all?(Prism::LocalVariableReadNode) && list.name != item.name
    return unless fn.parameters.keywords.map(&:name).sort == [list.name,item.name].sort
    nodes = [host]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    calls = nodes.grep(Prism::CallNode).select { _1.name == fn.name }
    return unless calls.one?
    single = calls.first
    parent = members.grep(Prism::DefNode).find do |enclosing|
      Prism::StatementsNode === enclosing.body && enclosing.body.body == [single]
    end or return
    proof = proofs.fetch(parent.name) { return }
    return unless proof[:digest] == Digest::SHA256.hexdigest(source)
    return unless proof[:args].size == 1 && proof[:trace].size == 3
    incoming = proof[:trace][1]
    return unless incoming[:method] == fn.name
    env = incoming.fetch(:env)
    array,element = env.values_at(list.name,item.name)
    return unless Array === array && !array.empty? && [element] == proof[:args] && proof[:result] == array + [element]
    types = {list.name => "[#{array.join(", ")}]",item.name => element}
    inputs = fn.parameters.keywords.map { |k| "#{k.name}: #{types.fetch(k.name)}" }.join(", ")
    {name:fn.name,inputs:,element:,result:proof[:result],caller:parent.name,site:single.location.start_offset,
     assumes:"Private entry closed to exactly the observed target, no reflective calls or aliases, no old reference after mutation"}
  end
end
