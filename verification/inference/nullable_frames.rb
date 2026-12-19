# frozen_string_literal: true

require_relative "nominal_inputs"
require_relative "forward_frames"

# Nil is a seed, never a missing edge. Limit this experiment to a
# two-arm entry whose branches each make one private call.
class NullableInputs < NominalInputs
  private

  def visit(node)
    if @entry && node.is_a?(Prism::IfNode) && node.subsequent.is_a?(Prism::ElseNode)
      raise Unsupported unless node.predicate.is_a?(Prism::LocalVariableReadNode) && node.predicate.name == @formal
      visit(node.statements)
      visit(node.subsequent.statements)
    elsif @entry && node.is_a?(Prism::CallNode) && !node.receiver &&
          node.arguments&.arguments&.first.is_a?(Prism::NilNode)
      name = node.name.to_s
      line = node.location.start_line
      calls = @calls.select { _1.path == @path && _1.line == line && _1.name == name }
      raise Unsupported unless calls.one? && calls.first.arguments.first.last == "nil"
      raise Unsupported unless @equations.key?(name) && !node.block
      raise Unsupported unless node.arguments.arguments.drop(1).all? do |arg|
        arg.is_a?(Prism::TrueNode) || arg.is_a?(Prism::FalseNode)
      end
      @sites << [@path, line, name]
      @equations.fetch(name).values << "nil"
    else
      super
    end
  end
end

class NullableFrames < ForwardFrames
  private

  def enter(name, values)
    if name == :start
      @guards = {}
    elsif values.include?(:external)
      raise Unsupported
    end
    super
  end

  # Entering the else arm fixes this same local to falsey for nested
  # tests. There are no assignments or calls to arbitrary code in the
  # accepted entry language.
  def split(test, yes, no, env)
    raise Unsupported unless test.type == :lvar
    name = test.children.first
    return visit(@guards.fetch(name) ? yes : no, env) if @guards.key?(name)
    @guards[name] = true
    visit(yes, env)
    @guards[name] = false
    visit(no, env)
    @guards.delete(name)
  end

  def atom(node, env)
    node.type == :nil ? "nil" : super
  end

  def visit(node, env)
    case node&.type
    when :if
      test, yes, no = node.children
      case atom(test, env)
      when :external then split(test, yes, no, env)
      when true then visit(yes, env)
      when false, "nil" then visit(no, env)
      else raise Unsupported
      end
    when :csend
      receiver, name, *args = node.children
      raise Unsupported unless name == @observer && args.empty? &&
                               ["nil", "::#{@constructor}"].include?(atom(receiver, env))
    else super
    end
  end
end
