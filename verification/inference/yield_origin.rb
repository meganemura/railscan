# frozen_string_literal: true

require_relative "heap_evidence"

# A conditional proof for fresh literal arrays with ordinary Array#each
# and #<<. The observer sees only the yielded object, not the array.
# Excludes effectful predicates, reflection and arbitrary iteration code.
class YieldOrigin
  class Unsupported < StandardError; end

  def self.inspect_method(definition, constructor:, observer:)
    new(constructor, observer).check(definition)
  rescue Unsupported
    :open
  end

  def initialize(constructor, observer)
    @constructor = constructor
    @observer = observer
    @known = Set.new
    @length_floor = {}
    @heap = AliasEvidence.new
  end

  def check(definition)
    raise Unsupported unless definition.type == :def
    _, args, body = definition.children
    raise Unsupported unless args.children.all? { _1.type == :arg }
    @inputs = args.children.map { _1.children.first }
    statements = seq(body).dup
    iteration = statements.pop
    raise Unsupported unless iteration&.type == :block
    statements.each { transfer(_1) }
    call, args, inside = iteration.children
    raise Unsupported unless call.type == :send && call.children.drop(1) == [:each]
    raise Unsupported unless args.children.one? && args.children.first.type == :procarg0
    formal = args.children.first.children.first
    raise Unsupported unless formal.is_a?(Symbol)
    raise Unsupported if @known.include?(formal) || @inputs.include?(formal)
    receiver = call.children.first
    if receiver&.type == :array
      target = Object.new
      allocate(target, receiver)
    else
      target = local(receiver)
    end
    seen = false
    seq(inside).each do |statement|
      if statement.type == :send && statement.children.take(2) == [nil, @observer]
        arg = statement.children[2]
        raise Unsupported unless statement.children.size == 3 && arg.type == :lvar && arg.children == [formal]
        seen = true
      else
        # An append after a send can reach it on the next iteration.
        # With no rebinding in the block, repeated escapes are idempotent.
        append(statement)
      end
    end
    raise Unsupported unless seen
    @heap.known?(target) ? :local : :tainted
  end

  private

  def seq(node)
    raise Unsupported unless node
    node.type == :begin ? node.children : [node]
  end

  def local(node)
    raise Unsupported unless node&.type == :lvar && @known.include?(node.children.first)
    node.children.first
  end

  def trusted?(value)
    return false if value.type == :lvar && @inputs.include?(value.children.first)
    receiver = value.children.first
    raise Unsupported unless value.type == :send && value.children.drop(1) == [:new] &&
                             receiver&.type == :const && receiver.children == [nil, @constructor]
    true
  end

  def allocate(name, literal)
    raise Unsupported if literal.children.empty?
    @heap.step(:fresh, name)
    @length_floor[name] = [literal.children.size]
    literal.children.each { @heap.step(:escape, name) unless trusted?(_1) }
  end

  def transfer(node)
    return append(node) unless node.type == :lvasgn
    dst, src = node.children
    raise Unsupported if @inputs.include?(dst)
    if src.type == :array
      allocate(dst, src)
    else
      @heap.step(:copy, dst, local(src))
      @length_floor[dst] = @length_floor.fetch(local(src))
    end
    @known.add(dst)
  end

  def append(node)
    conditional = node.type == :if
    if conditional
      test, yes, no = node.children
      lhs, op, rhs = test.children
      raise Unsupported unless !no && yes && test.type == :send && test.children.size == 3 && op == :== &&
                               rhs&.type == :int && lhs&.type == :send && lhs.children.drop(1) == [:length]
      return if @length_floor.fetch(local(lhs.children.first)).first > rhs.children.first
      node = yes
    end
    receiver, name, value = node.children
    raise Unsupported unless node.type == :send && name == :<< && node.children.size == 3
    dst = local(receiver)
    @heap.step(:escape, dst) unless trusted?(value)
    @length_floor.fetch(dst)[0] += 1 unless conditional
  end
end
