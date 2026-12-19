# Static, conditional action outcomes. Never use these for edits.
require "prism"
require "json"
require "digest"
require "rbs"

class Exits
  API = {redirect_to:"::Integer",head:"true",render:"::String"}.freeze
  BACK = [:redirect_back,:redirect_back_or_to].freeze
  Value = Data.define(:kind,:type,:offset,:needs)
  attr_reader :trace
  def initialize(off:[],simple:false,helpers:{},expand:true)
    @off,@simple,@trace = off,simple,[]
    @helpers,@expand = helpers,expand
  end

  def value(n,type,needs=[])
    [Value.new(:next,type,n&.location&.start_offset,needs)]
  end

  def bind(paths)
    paths.flat_map do |v|
      next v unless v.kind == :next
      yield(v).map { |w| w.with(needs:v.needs | w.needs) }
    end.uniq
  end

  def truth(v)
    return [true,false] unless v.type
    [!%w[nil false].include?(v.type)]
  end

  def inspect_nested(n)
    return unless n
    hit = n.breadth_first_search do |x|
      x.is_a?(Prism::ReturnNode) || x.is_a?(Prism::RetryNode) || x.is_a?(Prism::RedoNode)
    end
    throw :gap,"nested control" if hit
  end

  def visit(n)
    case n
    when nil,Prism::NilNode then value(n,"nil")
    when Prism::TrueNode then value(n,"true")
    when Prism::FalseNode then value(n,"false")
    when Prism::IntegerNode then value(n,"::Integer")
    when Prism::StringNode,Prism::InterpolatedStringNode
      inspect_nested(n)
      value(n,"::String")
    when Prism::StatementsNode
      if @simple
        n.body.take(n.body.size-1).each { inspect_nested(_1) }
        return visit(n.body.last)
      end
      n.body.reduce(value(n,"nil")) do |xs,stmt|
        break xs unless xs.any? { _1.kind == :next }
        after = visit(stmt)
        # A discarded normal value is irrelevant. Keep control dependencies.
        xs.reject { _1.kind == :next } | after.map { |w|
          live = xs.select { _1.kind == :next }.flat_map(&:needs).grep(/^control\//)
          w.with(needs:w.needs | live)
        }
      end
    when Prism::ReturnNode
      throw :gap,"early exit disabled" if @simple
      args = n.arguments&.arguments || []
      throw :gap,"multiple or splatted return" if args.size > 1 || Prism::SplatNode === args.first
      @trace << ["return",n.location.start_line]
      visit(args.first).map { _1.kind == :next ? _1.with(kind: :return,offset:n.location.start_offset) : _1 }
    when Prism::IfNode,Prism::UnlessNode
      throw :gap,"branch disabled" if @simple
      arms = [n.statements,Prism::IfNode === n ? n.subsequent : n.else_clause]
      arms.reverse! if Prism::UnlessNode === n
      branch(n,n.predicate) { |yes,_| visit(arms[yes ? 0 : 1]) }
    when Prism::ElseNode,Prism::ParenthesesNode
      visit(n.is_a?(Prism::ElseNode) ? n.statements : n.body)
    when Prism::AndNode,Prism::OrNode
      throw :gap,"short circuit disabled" if @simple
      branch(n,n.left) { |yes,v| yes == (Prism::AndNode === n) ? visit(n.right) : [v] }
    when Prism::CaseNode
      throw :gap,"case disabled" if @simple
      inspect_nested(n.predicate)
      arms = n.conditions.flat_map do |arm|
        arm.conditions.each { inspect_nested(_1) }
        visit(arm.statements)
      end
      @trace << ["case",n.location.start_line]
      arms | visit(n.else_clause)
    when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode
      if @simple || !@expand
        inspect_nested(n)
        return value(n,nil)
      end
      visit(n.value)
    when Prism::BeginNode
      throw :gap,"handler disabled" if @simple
      base = visit(n.statements)
      if n.else_clause
        base = bind(base) { visit(n.else_clause) }
      end
      arm = n.rescue_clause
      while arm
        arm.exceptions.each { inspect_nested(_1) }
        @trace << ["rescue",arm.location.start_line]
        base |= visit(arm.statements)
        arm = arm.subsequent
      end
      if n.ensure_clause
        cleanup = visit(n.ensure_clause.statements)
        # An unconditional ensure return replaces even an exceptional exit.
        @trace << ["ensure",n.ensure_clause.location.start_line]
        base = (cleanup.any? { _1.kind == :next } ? base : []) | cleanup.reject { _1.kind == :next }
      end
      base
    when Prism::CallNode
      inspect_nested(n)
      if @expand && !@simple && n.attribute_write? && !n.safe_navigation? && n.arguments && n.arguments.arguments.any?
        return visit(n.arguments.arguments.last)
      end
      return value(n,nil) if n.receiver || n.block || n.attribute_write? || @off.include?(n.name)
      if [:raise,:fail].include?(n.name)
        throw :gap,"raise disabled" if @simple
        @trace << ["raise",n.location.start_line]
        return [Value.new(:raise,nil,n.location.start_offset,["control/#{n.name}"])]
      end
      if BACK.include?(n.name) && @expand && !@simple && !@off.include?(:redirect_to)
        return value(n,API[:redirect_to],[n.name.to_s,"redirect_to"])
      end
      api = API[n.name]
      return value(n,api,[n.name.to_s]) if api
      if @expand && !@simple && (summary = @helpers[n.name])
        @trace << ["caller",n.location.start_line,summary[:id]]
        return summary[:types].map { |t| Value.new(:next,t,n.location.start_offset,[summary[:id]]) }
      end
      value(n,nil)
    else
      inspect_nested(n)
      value(n,nil)
    end
  end

  def branch(n,test)
    paths = visit(test)
    bind(paths) do |v|
      opts = truth(v)
      @trace << [n.type,n.location.start_line,opts]
      opts.flat_map { |yes| yield(yes,v) }.map { |w|
        w.with(needs:w.needs | v.needs.map { "control/"+_1.delete_prefix("control/") })
      }
    end
  end

  def result(node)
    reason = catch(:gap) do
      states = visit(node.body)
      exits = states.reject { _1.kind == :raise }
      types = exits.map(&:type).uniq
      why = if types.empty? then "no normal exit" elsif types.include?(nil) then "unknown normal value" end
      return {type:why ? nil : types.sort.join(" | "),reason:why,
        exits:states.map(&:to_h),trace:trace.uniq}
    end
    {type:nil,reason:reason,trace:trace.uniq}
  end
end
