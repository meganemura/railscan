# frozen_string_literal: true
require "prism"
require "json"
require "digest"

module KeyedMemo
  module_function

  def local?(n,name)
    Prism::LocalVariableReadNode === n && n.name == name
  end

  def call?(n,name)
    Prism::CallNode === n && n.name == name && !n.block && !n.safe_navigation?
  end

  def plain?(n)
    Prism::CallNode === n && !n.receiver && !n.arguments && !n.block
  end

  def shape(fn,writes)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 4
    key,init,guard,read = fn.body.body
    return unless Prism::LocalVariableWriteNode === key && Prism::ArrayNode === key.value
    return unless Prism::LocalVariableWriteNode === init && Prism::InstanceVariableReadNode === init.value
    return unless key.name != init.name && local?(read,init.name)
    return unless Prism::UnlessNode === guard && !guard.else_clause && guard.statements&.body&.one?
    cmp = guard.predicate
    return unless call?(cmp,:==) && cmp.arguments&.arguments&.one? && local?(cmp.arguments.arguments.first,key.name)
    prior = cmp.receiver
    return unless Prism::CallNode === prior && prior.safe_navigation? && !prior.arguments && !prior.block && local?(prior.receiver,init.name)
    next_local = guard.statements.body.first
    return unless Prism::LocalVariableWriteNode === next_local && next_local.name == init.name
    store = next_local.value
    return unless Prism::InstanceVariableWriteNode === store && store.name == init.value.name && writes[store.name] == [store]
    factory = store.value
    return unless Prism::CallNode === factory && !factory.receiver && !factory.block && factory.arguments&.arguments&.one?
    return unless local?(factory.arguments.arguments.first,key.name)
    return if fn.body.breadth_first_search { |n| %i[block_node lambda_node rescue_node ensure_node yield_node return_node].include?(n.type) }
    {field:store.name,reader:prior.name,factory:factory.name,line:store.location.start_line,
     invariant:"empty or previous normal factory result; nil cannot equal an Array key"}
  end

  def projection(fn,field,names)
    return unless Prism::StatementsNode === fn.body
    tail = fn.body.body.last
    return unless call?(tail,:freeze) && !tail.arguments
    ctor = tail.receiver
    return unless call?(ctor,:new) && Prism::ConstantReadNode === ctor.receiver
    args = ctor.arguments&.arguments
    return unless args && args.size == names.size && names.uniq.size == names.size && names.include?(field)
    return if args.any? { |a| %i[splat_node keyword_hash_node forwarding_arguments_node].include?(a.type) }
    return if fn.body.breadth_first_search { |n| %i[return_node block_node rescue_node ensure_node yield_node].include?(n.type) }
    arg = args[names.index(field)]
    return unless Prism::CallNode === arg && !arg.receiver && !arg.block
    [ctor.receiver.name,arg.name]
  end
end

module KeyedMemo
  module_function

  def consumer(fn,types,owner)
    return unless Prism::StatementsNode === fn.body
    return if fn.body.breadth_first_search { |n| %i[break_node next_node yield_node rescue_node ensure_node lambda_node].include?(n.type) }
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.grep(Prism::ReturnNode).any?(&:arguments)
    tail = fn.body.body.last
    if Prism::CallNode === tail && tail.name == :find && !tail.arguments && !tail.safe_navigation? &&
        Prism::BlockNode === tail.block && plain?(tail.receiver)
      dep = tail.receiver.name
      return unless types[dep] == "::Array[::#{owner}]"
      return ["(::#{owner} | nil)",dep,"standard Array#find, no explicit fallback, no escaping block"]
    end
    return unless call?(tail,:!) && !tail.arguments && call?(tail.receiver,:nil?) && !tail.receiver.arguments
    return if nodes.any? { Prism::ReturnNode === _1 }
    input = tail.receiver.receiver
    return unless Prism::CallNode === input && !input.block && !input.safe_navigation?
    if !input.receiver && types[input.name]
      return ["bool",input.name,"standard nil? and boolean negation"]
    elsif plain?(input.receiver) && types[input.receiver.name] && !input.arguments
      return ["bool",input.receiver.name,"ordinary field read, standard nil? and boolean negation"]
    end
  end
end
