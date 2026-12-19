# frozen_string_literal: true

require "sigfactory"
require_relative "heap_evidence"

# The only assumed library operations are the standard Array literal,
# << and last. No inference for arbitrary sends or user-defined arrays.
class ArraySlice
  # Split only on immutable parameters read directly as conditions. Never
  # identify repeated method calls, even if they have the same source.
  def partition(method)
    body = method.children.last
    return :unsupported unless body&.type == :begin
    conditions = body.children.select { _1.type == :if }.map { _1.children.first }
    return :unsupported unless conditions.all? { _1.type == :lvar }
    names = conditions.map { _1.children.first }.uniq
    return analyze(method) if names.size > 2
    results = [true, false].repeated_permutation(names.size).map do |flags|
      analyze(method, names.zip(flags).to_h)
    end
    return :unsupported if results.include?(:unsupported)
    results.include?(:withdraw) ? :withdraw : :integer
  end

  def analyze(method, assumptions = {})
    @assumptions = assumptions
    @state = AliasEvidence.new
    @bound = Set.new
    return :unsupported unless method.type == :def
    _, params, body = method.children
    return :unsupported unless params.children.all? { _1.type == :arg }
    @inputs = params.children.map { _1.children.first }
    return :unsupported unless body&.type == :begin
    statements = body.children.dup
    read = statements.pop
    return :unsupported unless read.type == :send && read.children.drop(1) == [:last]
    return :unsupported unless statements.all? { lower(_1) }
    target = local(read.children.first)
    return :unsupported unless target
    @state.known?(target) ? :integer : :withdraw
  end

  private

  def local(node)
    node.children.first if node&.type == :lvar && @bound.include?(node.children.first)
  end

  def input?(node)
    node&.type == :lvar && @inputs.include?(node.children.first)
  end

  def lower(node, conditional = false)
    return false unless node
    first, second, third = node.children
    case node.type
    when :lvasgn
      return false if @inputs.include?(first) || !second
      if second.type == :array && second.children.size == 1 && second.children.first.type == :int
        return false if conditional
        @state.step(:fresh, first)
      elsif (src = local(second))
        return false if conditional && !@bound.include?(first)
        @state.step(conditional ? :maybe_copy : :copy, first, src)
      else
        return false
      end
      @bound.add(first)
    when :if
      return false if conditional || !input?(first) || third
      name = first.children.first
      return lower(second, true) unless @assumptions.key?(name)
      !@assumptions.fetch(name) || lower(second)
    when :masgn
      return false unless first.type == :mlhs && second.type == :array
      return false unless first.children.size == 2 && first.children.all? { _1.type == :lvasgn }
      targets = first.children.map { _1.children.first }
      return false unless second.children.map { local(_1) } == targets.reverse
      @state.step(conditional ? :maybe_swap : :swap, *targets)
      true
    when :send
      receiver = local(first)
      return false unless receiver && second == :<< && input?(third) && node.children.size == 3
      @state.step(:escape, receiver)
      true
    else false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  cases = {
    "a << x" => :integer,
    "b = a; a << x" => :withdraw,
    "b = a if flag; a << x" => :withdraw,
    "b = a; a = [2]; a << x" => :integer,
    "a, b = b, a if flag; a << x" => :integer,
    "b = a; a, b = b, a if flag; a << x" => :withdraw,
    "b << x if flag" => :withdraw,
    "b << x; b = [2]" => :integer,
    "b = a if flag; a = [2] if flag" => :unsupported,
    "b = [x]" => :unsupported,
    "b = [a]" => :unsupported,
    "other(b)" => :unsupported,
    "b.replace([x])" => :unsupported,
    "x = b; x << x" => :unsupported,
    "b << x if other(b)" => :unsupported,
    "b, a = a, a if flag" => :unsupported
  }
  analyzer = ArraySlice.new
  cases.each do |ops, expected|
    source = "def f(flag, x); a = [1]; b = [1]; #{ops}; b.last; end"
    node = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("test", 1, source: source))
    result = analyzer.analyze(node)
    raise [source, expected, result].inspect unless result == expected
    next if result == :unsupported
    instance = Class.new { class_eval(source) }.new
    safe = [true, false].map { instance.f(_1, :outside) }.all?(Integer)
    raise source unless (result == :integer) == safe
  end
  puts cases.values.tally
  correlated = {
    "b = a if flag; a = [2] if flag; a << x" => :integer,
    "b = a if flag; a = [2] if other; a << x" => :withdraw,
    "b = a if flag; a << x if other" => :withdraw,
    "a << x; a, b = b, a if flag; a, b = b, a if flag" => :integer,
    "a << x; a, b = b, a if flag; a, b = b, a if other" => :withdraw,
    "b = a if flag; flag = other; a << x if flag" => :unsupported,
    "b = a if probe; a = [2] if probe; a << x" => :unsupported,
    "a << x if flag; unknown(b) if flag" => :unsupported
  }
  correlated.each do |ops, expected|
    source = "def f(flag, other, x); a = [1]; b = [1]; #{ops}; b.last; end"
    node = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("test", 1, source: source))
    result = analyzer.partition(node)
    if ops.include?("probe")
      alternating = Class.new do
        class_eval(source)
        def probe = (@probe = !@probe)
      end.new
      raise source unless alternating.f(true, true, :outside) == :outside
    end
    raise [source, expected, result].inspect unless result == expected
    next if result == :unsupported
    instance = Class.new { class_eval(source) }.new
    values = [true, false].repeated_permutation(2).map { |a, b| instance.f(a, b, :outside) }
    raise source unless (result == :integer) == values.all?(Integer)
    puts [ops, analyzer.analyze(node), result].join("\t")
  end
end
