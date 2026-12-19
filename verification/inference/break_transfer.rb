# frozen_string_literal: true
require "prism"
require "digest"
require "json"
require "rbs"

# Restricted normal exits of ordinary each and reverse_each over a
# nonempty fresh literal. Method and field edges require a closed owner.
module BreakTransfer
  module_function

  def literal(expr)
    case expr
    when Prism::ArrayNode
      return if expr.elements.empty?
      inner = expr.elements.map { literal(_1) or return }.uniq
      "::Array[#{inner.join(" | ")}]"
    when Prism::IntegerNode then "::Integer"
    when Prism::StringNode then "::String"
    when Prism::SymbolNode then "::Symbol"
    when Prism::NilNode then "nil"
    end
  end

  def exit_fact(expr,fn)
    return unless Prism::CallNode === expr && [:each,:reverse_each].include?(expr.name) && !expr.arguments && !expr.safe_navigation?
    array = expr.receiver
    return unless Prism::ArrayNode === array && !array.elements.empty?
    elements = array.elements.map { literal(_1) or return }.uniq
    block = expr.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    if block.parameters
      return unless Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
      params = block.parameters.parameters
      return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds
      param = params.requireds.first
      return unless Prism::RequiredParameterNode === param
    end
    action = block.body.body.first
    alternatives = []
    if Prism::IfNode === action
      guard = action.predicate
      return unless Prism::LocalVariableReadNode === guard && guard.depth == 1 && fn.parameters&.requireds&.any? { _1.name == guard.name }
      return unless !action.subsequent && action.statements&.body&.one?
      alternatives << "::Array[#{elements.join(" | ")}]"
      action = action.statements.body.first
    end
    return unless Prism::BreakNode === action
    values = action.arguments&.arguments || []
    return if values.size > 1
    result = values.empty? ? "nil" : literal(values.first)
    if param && Prism::LocalVariableReadNode === values.first && values.first.depth.zero? && values.first.name == param.name
      # The guard (if any) is invariant throughout the loop.
      index = expr.name == :each ? 0 : array.elements.length - 1
      result = literal(array.elements.fetch(index))
      binding = {parameter:param.location.start_offset,index:,read:values.first.location.start_offset}
    end
    return unless result
    {binding:,types:(alternatives+[result]).uniq,origin:action.location.start_offset,call:expr.location.start_offset,
      axiom:"standard Array##{expr.name}, nonempty literal, break exits the yielding call"}
  end

  def expression(expr,fn,locals,known,projections)
    fact = exit_fact(expr,fn)
    return fact if fact
    case expr
    when Prism::LocalVariableReadNode
      locals[expr.name] if expr.depth.zero?
    when Prism::InstanceVariableReadNode
      value = known[expr.name] or return
      value.merge(types:(value[:types]+["nil"]).uniq)
    when Prism::CallNode
      return if expr.receiver || expr.block
      if expr.arguments
        projection = projections[expr.name] or return
        args = expr.arguments.arguments
        return unless args.size == projection[:arity]
        values = args.map { |arg| expression(arg,fn,locals,known,projections) || literal(arg) or return }
        value = values.fetch(projection[:index])
        return unless Hash === value
        edge = projection.merge(offset:expr.location.start_offset,method:expr.name)
        return value.merge(contexts:[*value[:contexts],edge])
      end
      known[expr.name]
    when Prism::ArrayNode
      return unless expr.elements.one?
      value = expression(expr.elements.first,fn,locals,known,projections) or return
      value.merge(types:["::Array[#{value[:types].join(" | ")}]"])
    end
  end

  def evaluate(fn,known,projections)
    return unless Prism::StatementsNode === fn.body
    locals = {}
    result = nil
    fn.body.body.each do |expr|
      case expr
      when Prism::LocalVariableWriteNode
        result = expression(expr.value,fn,locals,known,projections)
        return unless result || literal(expr.value)
        locals[expr.name] = result
      when Prism::InstanceVariableWriteNode
        result = expression(expr.value,fn,locals,known,projections)
        return unless result || literal(expr.value)
      else
        return unless expr.equal?(fn.body.body.last)
        result = expression(expr,fn,locals,known,projections)
      end
    end
    result
  end

  def solve(source)
    parsed = Prism.parse(source)
    return {} unless parsed.success? && parsed.value.statements.body.one?
    owner = parsed.value.statements.body.first
    return {} unless Prism::ClassNode === owner && Prism::StatementsNode === owner.body
    methods = owner.body.body
    return {} unless methods.all? { Prism::DefNode === _1 && !_1.receiver }
    return {} unless methods.map(&:name).uniq.size == methods.size
    nodes = [owner]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") && !(Prism::InstanceVariableReadNode === _1) }.group_by(&:name)
    # A positional projection is universal in its inputs. Instantiate
    # only at a direct call, without seeding a global parameter slot.
    projections = {}
    methods.each do |fn|
      next unless fn.parameters && fn.parameters.compact_child_nodes == fn.parameters.requireds
      params = fn.parameters.requireds
      next unless params.all? { Prism::RequiredParameterNode === _1 }
      next unless Prism::StatementsNode === fn.body && fn.body.body.one?
      read = fn.body.body.first
      next unless Prism::LocalVariableReadNode === read && read.depth.zero?
      index = params.rindex { _1.name == read.name }
      next unless index && params.map(&:name).uniq.size == params.size
      projections[fn.name] = {index:,arity:params.size,definition:fn.location.start_offset}
    end
    known = {}
    loop do
      size = known.size
      methods.each do |fn|
        next if known.key?(fn.name)
        fact = evaluate(fn,known,projections) or next
        path = [*fact[:path],fn.name]
        known[fn.name] = fact.merge(path:)
        last = fn.body.body.last
        if Prism::InstanceVariableWriteNode === last && writes[last.name] == [last]
          known[last.name] = fact.merge(path:path+[last.name],types:(fact[:types]+["nil"]).uniq)
        end
      end
      break if size == known.size
    end
    known.transform_values do |fact|
      result = fact[:types].join(" | ")
      RBS::Parser.parse_type(result)
      fact.merge(result:,source:Digest::SHA256.hexdigest(source),verified:false,
        requires:"closed direct method dispatch and all writes, no reflective or foreign mutation")
    end
  end
end
