require_relative "collector"
require "action_dispatch"

# Only a call-local fact for a given field state, never a method signature.
module CachePath
  module_function
  def parse_one(src)
    p = Prism.parse(src)
    p.value.statements.body.first if p.success? && p.value.statements.body.size == 1
  end

  def route(src)
    d = parse_one(src)
    return unless Prism::DefNode === d && d.name == :each && !d.receiver &&
      d.parameters&.slice == "&block" && Prism::StatementsNode === d.body && d.body.body.one?
    test = d.body.body.first
    return unless Prism::IfNode === test && Prism::InstanceVariableReadNode === test.predicate &&
      Prism::ElseNode === test.subsequent && test.statements && test.subsequent.statements
    field = test.predicate.name
    arms = test.statements.body
    return unless arms.map(&:slice) == ["return enum_for(:each) unless block_given?", "yield #{field}"]
    tail = test.subsequent.statements.body
    return unless tail.size == 1 && Prism::CallNode === tail.first && tail.first.slice == "#{tail.first.name}(&block)"
    [field,tail.first.name]
  end

  # Evidence inputs are trusted abstract facts at this call, never sampled
  # from a running application's instance variables. Include object/epoch
  # and all call targets in a recheck before use.
  def check(collector,iterator,states:,roots:,sealed:false)
    d = parse_one(collector)
    shape = Collector.shape(d)
    arm = route(iterator)
    return {keep:false,gap: :source} unless shape && arm
    dependencies = [collector,iterator].map { Digest::SHA256.hexdigest(_1) }
    facts = []
    gaps = []
    gaps << :entry unless sealed && !roots.empty? && !states.empty?
    states.each do |state|
      case state
      when :exact_string
        facts << "::String"
      when :nil
        gaps << [:unverified_forward,arm.last]
      else
        gaps << :field
      end
    end
    eq = Inference::Equation.new(facts,[],gaps)
    answer = Inference::ResultGraph.new(element:eq).solve.fetch(:element)
    {keep:answer.settled?,sources:dependencies,field:arm.first,roots:,states:,equation:eq.to_h}
  end
end

if $PROGRAM_NAME == __FILE__
  def definition(method)
    file,line = method.source_location
    nodes = [Prism.parse_file(file).value]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    found = nodes.grep(Prism::DefNode).select { |d| d.location.start_line == line && d.name == method.name }
    raise unless found.one?
    found.first.slice
  end
  collector = definition(ActionDispatch::Response.instance_method(:body_parts))
  iterator = definition(ActionDispatch::Response::Buffer.instance_method(:each))
  roots = {stream:1,generation:2,receiver:0}
  [[:exact_string],[:nil],[:unknown],[:exact_string,:nil],[]].each do |states|
    evidence = CachePath.check(collector,iterator,states:,roots:,sealed:true)
    raise unless evidence[:keep] == (states == [:exact_string])
    raise if CachePath.check(collector,iterator,states:,roots:)[:keep]
    puts JSON.generate(evidence)
  end
  ["yield @other","yield @str_body; yield false","yield(@str_body) << false"].each do |edit|
    changed = iterator.sub("yield @str_body",edit)
    raise if CachePath.check(collector,changed,states:[:exact_string],roots:,sealed:true)[:keep]
  end
end
