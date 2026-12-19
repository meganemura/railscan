# Conditional trace of an already resolved method table. No source execution.
require_relative "../flow/flow"
require_relative "../../../tmp/effects1/element_origin"
require_relative "../../../tmp/two/result_graph"

class EffectPath
  Ref = Data.define(:id)
  class Stop < StandardError; end
  class Return < StandardError; end
  class Raised < StandardError; end

  def initialize(defs, escape: :unknown)
    @escape = escape
    @defs = defs
    @events, @stack, @heap, @fields, @escaped = [], [], {}, {}, Set.new
    @fuel = 400
  end

  def run(name, *args)
    status = :normal
    begin
      invoke(name, args)
    rescue Raised
      status = :raised
    rescue Stop, KeyError => e
      status = :unknown
      gap = e.message
    end
    {entry: name, inputs: args, callback: @escape, status:, gap:, events: @events}
  end

  def event(n, op, *data)
    @events << [op, n.location.start_offset, n.location.end_offset, @stack.dup, *data]
    @events.length - 1
  end

  def invoke(name, args)
    d = @defs.fetch(name)
    params = d.parameters&.compact_child_nodes || []
    names = params.map { |p| raise Stop, "parameter" unless Prism::RequiredParameterNode === p; p.name }
    raise Stop, "binding" if d.receiver || names.uniq != names || args.size != names.size
    @stack << [name, @events.size]
    begin
      event(d, :enter, args.map { tag(_1) })
      visit(d.body, names.zip(args).to_h)
    rescue Return
      :unused
    ensure
      @stack.pop
    end
  end

  def tag(x) = Ref === x ? {ref: x.id} : x

  def slots(ref)
    raise Stop, "receiver" unless Ref === ref
    raise Stop, "escaped" if @escaped.include?(ref)
    @heap.fetch(ref)
  end

  def allocate(n)
    r = Ref.new(@heap.size)
    @heap[r] = ArrayRuns.new(nil, 0)
    event(n, :alloc, r.id)
    r
  end

  def push(n, r, values)
    a = slots(r)
    values.each do |v|
      raise Stop, "element" if Ref === v || v == :unused
      ElementOrigin.append(a, [event(n, :write, r.id, a.size, v)])
    end
    r
  end

  def visit(n, env)
    raise Stop, "budget" if (@fuel -= 1) < 0
    case n
    when Prism::StatementsNode then n.body.map { visit(_1, env) }.last
    when Prism::ParenthesesNode then visit(n.body, env)
    when Prism::LocalVariableReadNode then env.fetch(n.name)
    when Prism::InstanceVariableReadNode then @fields.fetch(n.name)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      v = visit(n.value, env)
      event(n, :bind, n.name, tag(v))
      (Prism::InstanceVariableWriteNode === n ? @fields : env)[n.name] = v
    when Prism::ArrayNode
      values = n.elements.map { visit(_1, env) }
      push(n, allocate(n), values)
    when Prism::TrueNode, Prism::FalseNode, Prism::NilNode then ElementOrigin.evaluate(n, env)
    when Prism::IntegerNode then ElementOrigin.int(n)
    when Prism::ReturnNode
      raise Stop, "return value" if n.arguments
      event(n, :return)
      raise Return
    when Prism::BeginNode
      raise Stop, "rescue" if n.rescue_clause || n.else_clause
      begin
        visit(n.statements, env)
      ensure
        # Never let ensure mask an unsupported path.
        visit(n.ensure_clause.statements, env) if n.ensure_clause && !(Stop === $! || KeyError === $!)
      end
    when Prism::IfNode
      b = visit(n.predicate, env)
      raise Stop, "predicate" unless [:true, :false, :nil].include?(b)
      event(n, :test, b)
      return visit(n.statements, env) if b == :true
      n.subsequent ? visit(n.subsequent, env) : :nil
    when Prism::ElseNode then visit(n.statements, env)
    when Prism::CallNode then send_node(n, env)
    else raise Stop, "syntax #{n.class}"
    end
  end

  def send_node(n, env)
    raise Stop, "dispatch" if n.safe_navigation? || (n.attribute_write? && n.name != :[]=) ||
      n.arguments&.contains_keywords? || (n.block && n.name != :each && !(Prism::BlockArgumentNode === n.block && [:==, :push].include?(n.name)))
    if n.name == :new && Prism::ConstantReadNode === n.receiver && !n.arguments
      return ElementOrigin.evaluate(n, env)
    end
    r = visit(n.receiver, env) if n.receiver
    args = (n.arguments&.arguments || []).map { visit(_1, env) }
    if Prism::BlockArgumentNode === n.block
      # &expr is evaluated after the receiver and regular arguments.
      # Only nil avoids arbitrary conversion and block execution here.
      raise Stop, "block conversion" unless n.block.expression && visit(n.block.expression, env) == :nil
    end
    if !n.receiver
      raise Stop, "implicit block" if n.block
      case n.name
      when :consume
        raise Stop, "observer" unless args.one? && !(Ref === args.first) && args.first != :unused
        event(n, :observe, args.first)
      when :escape
        raise Stop, "escape contract" unless args.one? && Ref === args.first
        # Only for reviewed, normally returning callbacks. A callback
        # allowed to invoke arbitrary methods might call consume itself.
        roots = case @escape
        when :argument then [args.first]
        when :argument_and_fields then [args.first, *@fields.values.grep(Ref)]
        else raise Stop, "unknown callback"
        end
        roots.uniq.each do |ref|
          @escaped.add(ref)
          event(n, :escape, ref.id, @escape)
        end
      when :raise
        raise Stop, "raise arguments" unless args.empty?
        event(n, :raise)
        raise Raised
      else
        invoke(n.name, args)
      end
      return :unused
    end
    if n.name == :== && Integer === r && args.size == 1 && Integer === args.first
      return r == args.first ? :true : :false
    end
    a = slots(r)
    case n.name
    when :length
      raise Stop, "length" unless args.empty?
      event(n, :length, r.id, a.size)
      a.size
    when :push, :<<
      raise Stop, "arity" if n.name == :<< && args.size != 1
      push(n, r, args)
    when :[]=
      raise Stop, "store" unless n.attribute_write? && args.size == 2 && args.first == 0 &&
        a.size > 0 && !(Ref === args.last) && args.last != :unused
      event(n, :replace, r.id, 0, a.fetch(0))
      a.edit(:store, 0, event(n, :write, r.id, 0, args.last))
      args.last
    when :pop
      return allocate(n) if args == [0]
      raise Stop, "pop" unless args.empty?
      return :nil if a.size.zero?
      id = a.fetch(a.size - 1)
      event(n, :kill, r.id, a.size - 1, id)
      a.pop
      @events.fetch(id).last
    when :each
      block = n.block
      raise Stop, "each" unless args.empty? && Prism::BlockNode === block &&
        Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
      ps = block.parameters.parameters&.compact_child_nodes || []
      raise Stop, "block" unless ps.one? && Prism::RequiredParameterNode === ps.first
      key = ps.first.name
      saved = env.dup
      i = 0
      event(n, :begin, r.id)
      while i < slots(r).size
        id = a.fetch(i)
        event(n, :yield, r.id, i, id)
        local = env.merge(key => @events.fetch(id).last)
        visit(block.body, local)
        saved.each_key { |k| env[k] = local[k] unless k == key }
        i += 1
      end
      event(n, :end, r.id)
      r
    else raise Stop, "unknown send"
    end
  end
end
