require "prism"

module Callback
  module_function

  def local(n)
    n.name if Prism::LocalVariableReadNode === n
  end

  # Location evidence only. Neither the name << nor method(:<<) implies
  # ordinary Array dispatch. Binding and entry closure are separate premises.
  def extract(n)
    if Prism::LambdaNode === n
      ps = n.parameters
      return unless ps && ps.locals.empty? && ps.parameters
      args = ps.parameters.compact_child_nodes
      return unless args.size == 1 && Prism::RequiredParameterNode === args.first
      return unless Prism::StatementsNode === n.body && n.body.body.size == 1
      call = n.body.body.first
      return unless Prism::CallNode === call && call.name == :<< && !call.block && !call.safe_navigation?
      rhs = call.arguments&.arguments
      return unless rhs&.size == 1 && local(rhs.first) == args.first.name
      name = local(call.receiver)
      return unless name && name != args.first.name && call.receiver.depth == 1
      kind = :cell
    elsif Prism::CallNode === n && n.name == :method && !n.block && !n.safe_navigation?
      args = n.arguments&.arguments
      return unless args&.size == 1 && Prism::SymbolNode === args.first && args.first.unescaped == "<<"
      name = n.receiver ? local(n.receiver) : :self
      return unless name
      kind = :bound
    else
      return
    end
    [kind,name,n.location.start_offset,n.location.end_offset]
  end

  # A closed grammar for the two prior-loop operations. Exact source
  # regeneration below rejects extra effects, shadowing and unmodeled sends.
  def decode(src)
    parsed = Prism.parse(src)
    return unless parsed.success?
    d = parsed.value.statements.body.first
    return unless Prism::DefNode === d && Prism::StatementsNode === d.body
    _,a,b,reg,loop_node,read = d.body.body
    return unless Prism::LocalVariableWriteNode === a && Prism::ArrayNode === a.value
    return unless Prism::CallNode === reg && reg.arguments && reg.arguments.arguments.one?
    cb = extract(reg.arguments.arguments.first)
    return unless cb && [:a,:b].include?(cb[1])
    return unless Prism::CallNode === loop_node && Prism::BlockNode === loop_node.block &&
      Prism::StatementsNode === loop_node.block.body && Prism::CallNode === read
    ops = loop_node.block.body.body
    bind = ops.find { Prism::LocalVariableWriteNode === _1 }
    guard = ops.find { Prism::IfNode === _1 }
    return unless bind && guard && guard.statements
    edit = guard.statements.body.first
    test = guard.predicate
    return unless Prism::CallNode === edit && Prism::CallNode === test &&
      Prism::CallNode === test.receiver && test.arguments
    n = test.arguments.arguments.first
    return unless Prism::IntegerNode === n && n.value.between?(1,3)
    names = [loop_node.receiver,read.receiver,bind.value,edit.receiver,test.receiver.receiver].map { local(_1) }
    return unless (names - [:a,:b]).empty?
    size = a.value.elements.size
    return unless size.between?(1,3)
    spec = [size,*names, n.value,ops.first != guard,cb]
    spec if render(*spec) == src
  end

  def render(size,iter,read,bind,dst,guard,n,early,cb)
    callback = cb.first == :cell ? "->(v) { #{cb[1]} << v }" : "#{cb[1]}.method(:<<)"
    push = "#{dst} << other if #{guard}.length == #{n}"
    rebind = "poll; b = #{bind}; poll"
    body = early ? "#{rebind}; #{push}" : "#{push}; #{rebind}"
    "def run(other); a = [ParcelTicket.new]; a=[#{Array.new(size,'ParcelTicket.new').join(',')}]; b=[ParcelTicket.new]; register(#{callback}); #{iter}.each { |x| #{body} }; #{read}.each { |x| consume(x) }; end"
  end

  def analyze(src, closed: false)
    spec = decode(src)
    return {keep:false,gaps:[:syntax]} unless spec
    return {keep:false,gaps:[:inventory]} unless closed
    size,iter,read,bind,dst,guard,n,early,cb = spec
    init = {a:size,b:1}
    ops = [:poll,:bind,:poll]
    early ? ops.push(:push) : ops.unshift(:push)
    # i completed iterations, pc, live b, lengths of the original objects.
    # For the non-iterator only length == n and growth since allocation
    # matter. Collapse all greater lengths while preserving both predicates.
    first = [0,0,:b,size,1]
    ids = {first=>0}
    states = [first]
    rules = [[0,[]]]
    edges = []
    gaps = []
    ends = []
    states.each_with_index do |state,j|
      i,pc,b,la,lb = state
      lengths = {a:la,b:lb}
      ref = ->(name) { name == :a ? :a : b }
      link = lambda do |label,next_state|
        unless ids.key?(next_state)
          ids[next_state] = states.size
          states << next_state
        end
        k = ids.fetch(next_state)
        rules << [k,[j]]
        edges << [j,label,k]
      end
      if pc == 0
        if i == lengths.fetch(iter)
          r = ref.call(read)
          ends << [j,r,lengths[r] > init[r]]
          next
        end
        if i >= 20
          gaps << j
          next
        end
      end
      next_pc = (pc+1) % ops.size
      next_i = i + (next_pc.zero? ? 1 : 0)
      pass = [next_i,next_pc,b,la,lb]
      action = ops.fetch(pc)
      case action
      when :bind
        pass[2] = ref.call(bind)
        link.call(:bind,pass)
        next
      when :poll
        link.call(:resume,pass)
        target = cb.first == :bound ? cb[1] : ref.call(cb[1])
        pass = state.dup
      when :push
        if lengths.fetch(ref.call(guard)) != n
          link.call(:skip,pass)
          next
        end
        target = ref.call(dst)
      end
      limit = target == iter ? 21 : [init.fetch(target),n].max + 1
      pass[target == :a ? 3 : 4] = [lengths[target]+1,limit].min
      link.call([action,target],pass)
    end
    {states:, ends:, cut:gaps}
  end
end
