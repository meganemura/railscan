require_relative "../flow/flow"
require_relative "../../../tmp/two/result_graph"

require_relative "inventory"
module Callback
  module_function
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
    ranks = Flow.solve(rules)
    raise unless ranks.size == states.size
    reasons = []
    reasons << :budget unless gaps.empty?
    reasons << :external if ends.any?(&:last)
    reasons << :no_exit if ends.empty?
    eq = Inference::Equation.new(ends.empty? ? [] : ["::ParcelTicket"],[],reasons)
    answer = Inference::ResultGraph.new(sink:eq).solve.fetch(:sink)
    {sha:Digest::SHA256.hexdigest(src),spec:,states:,edges:,ends:,cut:gaps,ranks:,
      equation:eq.to_h,gaps:reasons,keep:answer.settled?}
  end
end
