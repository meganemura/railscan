require_relative "inventory"

# Every child must be translatable, even on a branch that never runs.
class Lower
  class Unsupported < StandardError; end
  attr_reader :sites

  def initialize(sha)
    @sha = sha
    @sites = []
  end

  def ir(op, arg = "", *xs)
    {node: {op: op, arg: arg.to_s, xs: xs}}
  end

  def fail_at(n)
    raise Unsupported, n.type.to_s
  end

  def site(n, selector)
    loc = n.location
    key = [@sha, loc.start_offset, loc.end_offset, selector, @sites.size].join(":")
    @sites << key
    key
  end

  def args(n)
    n ? n.arguments.map { |a| expr(a) } : []
  end

  def call(n)
    recv = n.receiver ? expr(n.receiver) : ir("self")
    key = site(n,n.name)
    values = args(n.arguments)
    if n.block
      b = n.block
      if b.is_a?(Prism::BlockArgumentNode)
        fail_at(b) unless b.expression.is_a?(Prism::SymbolNode)
        target = site(b,b.expression.unescaped)
        if n.name == :map && values.empty? && !n.safe_navigation?
          return ir("mapSymbol",key,recv,ir("symbolSend",target))
        end
        var = "$item"
        bind = ir("bind",var)
        body = ir("call",target,ir("get",var))
      else
        fail_at(b) unless b.is_a?(Prism::BlockNode)
        destructure = nil
        params = b.parameters
        if params.is_a?(Prism::ItParametersNode)
          var = "$it"
        elsif params.is_a?(Prism::BlockParametersNode) && params.locals.empty? &&
            params.parameters && params.parameters.requireds.size >= 2 &&
            params.parameters.compact_child_nodes == params.parameters.requireds &&
            params.parameters.requireds.all? { |p| Prism::RequiredParameterNode === p }
          names = params.parameters.requireds.map(&:name)
          fail_at(b) unless names.uniq == names
          var = "$tuple"
          slots = names.map { |name| ir("localSlot",name) }
          destructure = ir("unpack",site(params,"unpack.to_ary"),ir("get",var),*slots)
        else
          fail_at(b) unless params.nil? || (params.is_a?(Prism::BlockParametersNode) && params.locals.empty? &&
            params.parameters && params.parameters.compact_child_nodes.size == 1 &&
            params.parameters.requireds.first.is_a?(Prism::RequiredParameterNode))
          var = params&.parameters&.requireds&.first&.name
        end
        locals = b.locals - [var]
        bind = ir("bind",var,*locals.map { |x| ir("slot",x) })
        body = expr(b.body)
        body = ir("seq","",destructure,body) if destructure
      end
      if values.empty? && !n.safe_navigation? && bind[:node][:xs].empty? &&
          %i[each transaction map select reject filter tap then any? find].include?(n.name) &&
          !(n.name == :transaction && var)
        return ir(n.name.to_s,key,recv,bind,body)
      end
      return ir(n.safe_navigation? ? "safeBlock" : "sendBlock",key,recv,bind,body,*values)
    end
    if n.receiver.nil? && n.name == :raise
      return ir("raise",key,*values) if values.size == 1 && n.arguments.arguments.first.is_a?(Prism::StringNode)
      return ir("exception",key,*values)
    end
    op = n.attribute_write? ? "setter" : "call"
    ir(n.safe_navigation? ? "safe_#{op}" : op,key,recv,*values)
  end

  def expr(n)
    return ir("nil") unless n
    case n
    when Prism::StatementsNode then ir("seq","",*n.body.map { |x| expr(x) })
    when Prism::ParenthesesNode then expr(n.body)
    when Prism::NilNode then ir("nil")
    when Prism::TrueNode then ir("true")
    when Prism::FalseNode then ir("false")
    when Prism::SelfNode then ir("self")
    when Prism::ItLocalVariableReadNode then ir("get","$it")
    when Prism::InterpolatedRegularExpressionNode
      fail_at(n) unless n.opening == "/" && n.closing == "/" && n.parts.all? { |p|
        (Prism::StringNode === p && p.unescaped.ascii_only? && p.slice == p.unescaped) ||
          Prism::EmbeddedStatementsNode === p
      }
      ir("dispatch",site(n,"regexp"),ir("interp",site(n,"to_s"),*n.parts.map { |p| expr(p) }))
    when Prism::RegularExpressionNode, Prism::FloatNode
      ir("literal",site(n,n.type),ir("str",n.slice))
    when Prism::RangeNode
      ir("range",site(n,n.exclude_end? ? "..." : ".."),expr(n.left),expr(n.right))
    when Prism::ForwardingSuperNode, Prism::SuperNode, Prism::YieldNode
      fail_at(n) if n.respond_to?(:block) && n.block
      ir("dispatch",site(n,n.type),*(n.respond_to?(:arguments) ? args(n.arguments) : []))
    when Prism::IntegerNode then ir("int",n.value)
    when Prism::StringNode, Prism::SymbolNode
      s = n.unescaped.dup.force_encoding(Encoding::UTF_8)
      fail_at(n) unless s.valid_encoding?
      ir(n.is_a?(Prism::SymbolNode) ? "sym" : "str",s)
    when Prism::InterpolatedStringNode
      ir("interp",site(n,"to_s"),*n.parts.map { |x| expr(x) })
    when Prism::EmbeddedStatementsNode then expr(n.statements)
    when Prism::EmbeddedVariableNode then expr(n.variable)
    when Prism::ArrayNode then ir("array","",*n.elements.map { |x| expr(x) })
    when Prism::HashNode, Prism::KeywordHashNode
      if n.elements.any? { |e| Prism::AssocSplatNode === e || (Prism::AssocNode === e && Prism::ConstantReadNode === e.key) }
        parts = n.elements.map do |item|
          case item
          when Prism::AssocSplatNode
            fail_at(item) unless item.value
            ir("spread",site(item,"double.to_hash"),expr(item.value))
          when Prism::AssocNode
            fail_at(item) unless [Prism::SymbolNode,Prism::StringNode,Prism::ConstantReadNode].include?(item.key.class)
            ir("entry","",expr(item.key),expr(item.value))
          else fail_at(item)
          end
        end
        return ir(n.is_a?(Prism::HashNode) ? "mergeHash" : "mergeKeywords","",*parts)
      end
      xs = n.elements.flat_map do |a|
        fail_at(a) unless a.is_a?(Prism::AssocNode) && [Prism::SymbolNode,Prism::StringNode].include?(a.key.class)
        [expr(a.key),expr(a.value)]
      end
      fail_at(n) unless xs.each_slice(2).map(&:first).uniq.size * 2 == xs.size
      ir(n.is_a?(Prism::HashNode) ? "hash" : "kwargs","",*xs)
    when Prism::ImplicitNode then expr(n.value)
    when Prism::LocalVariableReadNode then ir("get",n.name)
    when Prism::DefinedNode
      fail_at(n) unless Prism::InstanceVariableReadNode === n.value
      ir("definedField",n.value.name)
    when Prism::InstanceVariableReadNode then ir("field",n.name)
    when Prism::MultiWriteNode
      fail_at(n) if (n.rest && !n.rest.is_a?(Prism::ImplicitRestNode)) || !n.rights.empty? || n.lefts.empty?
      slots = n.lefts.map do |slot|
        case slot
        when Prism::LocalVariableTargetNode then ir("localSlot",slot.name)
        when Prism::InstanceVariableTargetNode then ir("fieldSlot",slot.name)
        else fail_at(n)
        end
      end
      rhs = expr(n.value)
      ir("unpack",site(n,"unpack.to_ary"),rhs,*slots)
    when Prism::InstanceVariableOperatorWriteNode
      fail_at(n) unless n.binary_operator == :+
      ir("put",n.name,ir("call",site(n,:+),ir("field",n.name),expr(n.value)))
    when Prism::LocalVariableOperatorWriteNode
      fail_at(n) unless n.binary_operator == :+
      ir("let",n.name,ir("call",site(n,:+),ir("get",n.name),expr(n.value)))
    when Prism::LocalVariableWriteNode then ir("let",n.name,expr(n.value))
    when Prism::InstanceVariableWriteNode then ir("put",n.name,expr(n.value))
    when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
         Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode
      field = n.name.to_s.start_with?("@")
      ir(n.operator == "||=" ? "or" : "and","",ir(field ? "field" : "get",n.name),
         ir(field ? "put" : "let",n.name,expr(n.value)))
    when Prism::ConstantReadNode then ir("constant",site(n,n.name))
    when Prism::ConstantPathNode
      ir("constant",site(n,n.slice),*([n.parent].compact.map { |p| expr(p) }))
    when Prism::CallNode then call(n)
    when Prism::AndNode, Prism::OrNode
      ir(n.is_a?(Prism::AndNode) ? "and" : "or","",expr(n.left),expr(n.right))
    when Prism::IfNode
      ir("if","",expr(n.predicate),expr(n.statements),expr(n.subsequent))
    when Prism::UnlessNode
      ir("if","",expr(n.predicate),expr(n.else_clause),expr(n.statements))
    when Prism::ElseNode then expr(n.statements)
    when Prism::CaseNode
      fail_at(n) unless n.predicate
      arms = n.conditions.flat_map do |arm|
        body = expr(arm.statements)
        arm.conditions.flat_map { |test| [ir("test",site(test,"==="),expr(test)),body] }
      end
      ir("case","",expr(n.predicate),*arms,expr(n.else_clause))
    when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode
      values = args(n.arguments)
      fail_at(n) if values.size > 1
      ir(n.type.to_s.delete_suffix("_node"),"",values.first || ir("nil"))
    when Prism::RescueModifierNode
      ir("rescue","",expr(n.expression),expr(n.rescue_expression))
    when Prism::BeginNode
      body = expr(n.statements)
      r = n.rescue_clause
      if r
        fail_at(r) if n.else_clause
        if !r.subsequent && r.exceptions.empty? && !r.reference
          body = ir("rescue","",body,expr(r.statements))
        else
          handlers = []
          while r
            fail_at(r) if r.reference && !r.reference.is_a?(Prism::LocalVariableTargetNode)
            tests = r.exceptions.map do |pattern|
              fail_at(r) unless Prism::ConstantReadNode === pattern || Prism::ConstantPathNode === pattern
              ir("matchError",site(pattern,"rescue.==="),expr(pattern))
            end
            handlers << ir("handler",r.reference&.name,expr(r.statements),*tests)
            r = r.subsequent
          end
          body = ir("rescueCases","",body,*handlers)
        end
      end
      n.ensure_clause ? ir("ensure","",body,expr(n.ensure_clause.statements)) : body
    else fail_at(n)
    end
  end

  def self.compile(d,row)
    lower = new(row[:sha])
    row[:ir] = lower.expr(d.body)
    row[:sites] = lower.sites
  rescue Unsupported => e
    row[:missing] = {e.message => 1}
  end
end

Inventory.measure(*ARGV, Lower.method(:compile)) if $PROGRAM_NAME == __FILE__
