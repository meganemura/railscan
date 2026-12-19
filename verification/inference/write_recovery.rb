# frozen_string_literal: true
require_relative "heap_frame"
require_relative "tx_normal"
require_relative "write_effect"

module WriteRecovery
  module_function

  # A normal path carries a fact about one (self, field) pair.
  # Unknown invalidates it until the next definite argument write.
  def steps(body,field,arg)
    return unless Prism::StatementsNode === body
    body.body.map do |node|
      at = node.location.start_offset
      case node
      when Prism::InstanceVariableWriteNode
        value = node.value
        local = Prism::LocalVariableReadNode === value && value.depth.zero? && value.name == arg
        return unless local || literal?(value)
        op = node.name != field ? :preserve : local ? :writeArg : :unknown
        {at:,op:,literal:(literal_type(value) unless local)}
      when Prism::CallNode
        return if node.block || node.receiver || node.arguments || %i[eval binding local_variable_set].include?(node.name)
        {at:,op: :unknown,send:node.name}
      when Prism::IfNode,Prism::UnlessNode
        cond = node.predicate
        return unless Prism::LocalVariableReadNode === cond && cond.depth.zero? && cond.name == arg
        other = Prism::IfNode === node ? node.subsequent : node.else_clause
        return if other && !(Prism::ElseNode === other)
        yes = steps(node.statements,field,arg) or return
        no = other ? steps(other.statements,field,arg) : []
        return unless no
        {at:,op: :choice,positive:(Prism::IfNode === node),branches:[yes,no]}
      else
        return unless literal?(node)
        {at:,op: :preserve}
      end
    end
  end

  def literal?(node)
    [Prism::StringNode,Prism::IntegerNode,Prism::TrueNode,Prism::FalseNode,Prism::NilNode,Prism::SymbolNode].include?(node.class)
  end

  def transfer(steps,state=false)
    steps.each do |step|
      case step.fetch(:op)
      when :preserve then next
      when :unknown then state = false
      when :writeArg then state = true
      when :choice then state = step.fetch(:branches).all? { transfer(_1,state) }
      else raise ArgumentError
      end
    end
    state
  end

  def heap_steps(events,methods,rows,owner,helper)
    sites = [helper.body]
    sites.each { sites.concat(_1.compact_child_nodes) }
    events.flat_map do |event|
      if event[:op] == :choice
        paths = event[:branches].map { heap_steps(_1,methods,rows,owner,helper) }
        return if paths.include?(nil)
        next paths.flatten
      end
      next [] unless event[:send]
      defs = methods[event[:send]]
      return unless defs&.one? && !defs.first.parameters && Prism::StatementsNode === defs.first.body
      return unless defs.first.body.body.all? do |n|
        literal?(n) || (Prism::InstanceVariableWriteNode === n && literal?(n.value))
      end
      call = sites.find { Prism::CallNode === _1 && _1.location.start_offset == event[:at] } or return
      edge = TxNormal.match(call,rows,"::#{owner}##{event[:send]}") or return
      [edge.merge(body:defs.first.location.start_offset,effect: :literal_stores_only)]
    end
  end

  def literal_type(node)
    {Prism::IntegerNode=>"::Integer",Prism::StringNode=>"::String",Prism::SymbolNode=>"::Symbol",
     Prism::NilNode=>"nil",Prism::TrueNode=>"true",Prism::FalseNode=>"false"}[node.class]
  end

  # nil here denotes an open alternative. The Ruby value nil is "nil".
  def alternatives(events,field,methods,current=[nil])
    events.each do |event|
      case event[:op]
      when :writeArg then current = ["Result"]
      when :unknown
        if event[:send]
          body = methods.fetch(event[:send]).first.body.body
          write = body.reverse.find { Prism::InstanceVariableWriteNode === _1 && _1.name == field }
          current = [literal_type(write.value)] if write
        else
          current = [event[:literal]]
        end
      when :choice
        current = event[:branches].flat_map { alternatives(_1,field,methods,current) }.uniq
      when :preserve then next
      else raise ArgumentError
      end
    end
    current
  end

  def derive(source,owner,rows,boot,join:false)
    parsed = Prism.parse(source)
    return {} unless parsed.success? && boot
    members = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }.flat_map { _1.body&.body.to_a }
    methods = members.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    attrs = members.grep(Prism::CallNode).select { _1.name == :attr_reader && !_1.receiver && !_1.block }
      .flat_map { _1.arguments&.arguments.to_a }.grep(Prism::SymbolNode).map(&:unescaped)
    methods.each_with_object({}) do |(name,defs),result|
      next unless defs.one? && Prism::StatementsNode === defs.first.body && defs.first.body.body.size == 2
      fn = defs.first
      write,read = fn.body.body
      next unless [write,read].all? { Prism::CallNode === _1 && !_1.receiver && !_1.block } &&
        !read.arguments && write.arguments&.arguments&.one?
      next unless attrs.count(read.name.to_s) == 1 && !methods.key?(read.name) && methods[write.name]&.one?
      helper = methods[write.name].first
      next unless [fn,helper].all? { _1.parameters&.requireds&.one? && _1.parameters.compact_child_nodes == _1.parameters.requireds && Prism::RequiredParameterNode === _1.parameters.requireds.first }
      parameter = fn.parameters.requireds.first.name
      arg = write.arguments.arguments.first
      next unless Prism::LocalVariableReadNode === arg && arg.depth.zero? && arg.name == parameter
      field = :"@#{read.name}"
      events = steps(helper.body,field,helper.parameters.requireds.first.name) or next
      next unless join || transfer(events)
      frame = heap_steps(events,methods,rows,owner,helper) or next
      normal = alternatives(events,field,methods)
      next if normal.empty? || normal.include?(nil)
      parameter = nil unless normal.include?("Result")
      edges = [write,read].map { TxNormal.match(_1,rows,"::#{owner}##{_1.name}") }
      next if edges.include?(nil)
      result[name] = {heap:HeapFrame.obligation(frame),normal:,parameter:,boot:,source:Digest::SHA256.hexdigest(source),
        deps:edges+[{events:,field:,receiver: :self}],status: :conditional,
        requires:"normal completion, stable self and argument binding, ordinary attr_reader, exact bodies and no intervening effects"}
    end
  end
end
