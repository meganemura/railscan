# frozen_string_literal: true

require "prism"
require_relative "result_graph"

# Extract private forwarding edges independently of checker output. The
# closed fixture has one entry, one literal observer and no inherited or
# dynamically installed behavior. Reject rather than guess outside it.
class NominalInputs
  class Unsupported < StandardError; end

  def initialize(source, methods, calls, path: "chain.rb")
    @path = path
    @source = source
    @methods = methods
    @calls = calls
    @sites = []
  end

  def extract
    parsed = Prism.parse(@source)
    raise Unsupported unless parsed.success?
    classes = parsed.value.statements.body
    raise Unsupported unless classes.size == 2 && classes.all? do |node|
      node.is_a?(Prism::ClassNode) && node.constant_path.is_a?(Prism::ConstantReadNode) && !node.superclass
    end
    owner = classes.find { "::#{_1.constant_path.name}" == @methods.fetch(0).owner }
    raise Unsupported unless owner
    value = classes.find { !_1.equal?(owner) }
    observer = value.body.body
    raise Unsupported unless observer.one? && observer.first.is_a?(Prism::DefNode)
    sink = observer.first
    raise Unsupported unless !sink.receiver && !sink.parameters && sink.body.body.one? &&
                             sink.body.body.first.is_a?(Prism::IntegerNode)
    @value = value.constant_path.name
    @owner = owner.constant_path.name
    @sink = sink.name
    raise Unsupported unless @methods.all? { !_1.open && _1.owner == "::#{@owner}" }
    @equations = @methods.to_h { [_1.name, Inference::Equation.new([], [], [])] }
    entry, visibility, *private_defs = owner.body.body
    raise Unsupported unless visibility.is_a?(Prism::CallNode) && visibility.slice == "private"
    raise Unsupported unless [entry, *private_defs].all? { _1.is_a?(Prism::DefNode) && !_1.receiver }
    raise Unsupported unless private_defs.map { _1.name.to_s }.sort == @equations.keys.sort
    raise Unsupported if @equations.key?(entry.name.to_s)
    [entry, *private_defs].each do |definition|
      @caller = definition.name.to_s
      params = definition.parameters.compact_child_nodes
      raise Unsupported unless params.all? { _1.is_a?(Prism::RequiredParameterNode) }
      @formal = params.first.name
      @entry = definition.equal?(entry)
      visit(definition.body)
    end
    seen = @calls.filter_map do |call|
      next unless @equations.key?(call.name)
      raise Unsupported unless call.kind == "typed" && call.reached == ["::#{@owner}##{call.name}"]
      [call.path, call.line, call.name]
    end
    raise Unsupported unless seen.sort == @sites.sort && seen.uniq.size == seen.size
    @equations
  end

  private

  def visit(node)
    case node
    when Prism::StatementsNode then node.body.each { visit(_1) }
    when Prism::IfNode
      raise Unsupported unless node.predicate.is_a?(Prism::LocalVariableReadNode) && !node.subsequent
      visit(node.statements)
    when Prism::CallNode
      raise Unsupported if node.block
      if node.receiver
        raise Unsupported unless node.receiver.is_a?(Prism::LocalVariableReadNode) &&
                                 node.receiver.name == @formal && node.name == @sink && !node.arguments
        return
      end
      target = node.name.to_s
      row = @equations.fetch(target) { raise Unsupported }
      @sites << [@path, node.location.start_line, target]
      arg, *rest = node.arguments.arguments
      raise Unsupported unless rest.all? { _1.is_a?(Prism::TrueNode) || _1.is_a?(Prism::FalseNode) }
      if @entry && arg.is_a?(Prism::CallNode) && arg.receiver.is_a?(Prism::ConstantReadNode) &&
         arg.receiver.name == @value && arg.name == :new && !arg.arguments && !arg.block
        origin = @calls.select { _1.path == @path && _1.line == node.location.start_line && _1.name == target }
        raise Unsupported unless origin.one? && origin.first.arguments.first.last == "::#{@value}"
        row.values << "::#{@value}"
      elsif !@entry && arg.is_a?(Prism::LocalVariableReadNode) && arg.name == @formal
        row.dependencies << @caller
      else
        row.gaps << node.location.start_line
      end
    else raise Unsupported
    end
  end
end
