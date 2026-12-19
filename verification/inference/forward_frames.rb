# frozen_string_literal: true

require "set"

# A second check on a closed forwarding fragment. Frames preserve the
# correlation between the payload and literal control arguments. A
# repeated active frame may diverge: do not assume it falls through.
class ForwardFrames
  class Unsupported < StandardError; end

  def self.check(tree, claims, **options)
    new(tree, **options).check(claims)
  rescue Unsupported, KeyError
    false
  end

  def initialize(tree, constructor: nil, observer: nil)
    @constructor = constructor
    @observer = observer
    @methods = {}
    tree.children.last.children.each do |definition|
      next unless definition.type == :def
      name, args, body = definition.children
      raise Unsupported if @methods.key?(name)
      raise Unsupported unless args.children.all? { _1.type == :arg }
      @methods[name] = [args.children.map { _1.children.first }, body]
    end
    @active = Set.new
    @done = Set.new
    @inputs = Hash.new { |h, k| h[k] = Set.new }
  end

  def check(claims)
    enter(:start, Array.new(@methods.fetch(:start).first.size, :external))
    claims.all? { |name, types| @inputs.fetch(name, Set.new) == types }
  end

  private

  def enter(name, values)
    params, body = @methods.fetch(name)
    raise Unsupported unless values.size == params.size
    frame = [name, values]
    return if @done.include?(frame)
    raise Unsupported unless @active.add?(frame)
    @inputs[name.to_s] << values.first
    visit(body, params.zip(values).to_h)
    @active.delete(frame)
    @done << frame
  end

  def atom(node, env)
    case node.type
    when :int then "::Integer"
    when :str then "::String"
    when :true then true
    when :false then false
    when :lvar then env.fetch(node.children.first)
    when :send
      receiver, name, *args = node.children
      raise Unsupported unless @constructor && receiver&.type == :const &&
                               receiver.children == [nil, @constructor] && name == :new && args.empty?
      "::#{@constructor}"
    else raise Unsupported
    end
  end

  def visit(node, env)
    return unless node
    case node.type
    when :begin then node.children.each { visit(_1, env) }
    when :if
      test, yes, no = node.children
      condition = atom(test, env)
      raise Unsupported if condition == :external
      visit(condition ? yes : no, env)
    when :send
      receiver, name, *args = node.children
      if receiver
        raise Unsupported unless name == @observer && args.empty? && atom(receiver, env) == "::#{@constructor}"
        return
      end
      enter(name, args.map { atom(_1, env) })
    when :lvar then atom(node, env)
    else raise Unsupported
    end
  end
end
