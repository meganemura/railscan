require_relative "capture_scan"
require_relative "../../../tmp/two/result_graph"

module Collector
  module_function
  def local(node)
    node.name if Prism::LocalVariableReadNode === node
  end

  def shape(d)
    return unless Prism::DefNode === d && !d.parameters && !d.receiver &&
      Prism::StatementsNode === d.body && d.body.body.size == 3
    init,loop_node,ret = d.body.body
    return unless Prism::LocalVariableWriteNode === init && Prism::ArrayNode === init.value &&
      init.value.elements.empty? && local(ret) == init.name
    return unless Prism::CallNode === loop_node && !loop_node.arguments && !loop_node.safe_navigation? &&
      loop_node.name == :each && Prism::InstanceVariableReadNode === loop_node.receiver
    block = loop_node.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters &&
      block.parameters.locals.empty? && Prism::StatementsNode === block.body && block.body.body.size == 1
    params = block.parameters.parameters&.compact_child_nodes || []
    return unless params.size == 1 && Prism::RequiredParameterNode === params.first
    push = block.body.body.first
    return unless Prism::CallNode === push && push.name == :<< && !push.block && !push.safe_navigation? &&
      local(push.receiver) == init.name && push.receiver.depth == 1 &&
      push.arguments&.arguments&.size == 1 && local(push.arguments.arguments.first) == params.first.name
    {field:loop_node.receiver.name,array:init.name,callback:push.location.start_offset,
     return_alias:true,entry:d.location.start_offset}
  end

  # Conditional on sealed fresh receiver, ordinary literals/Array#<<,
  # one resolved iterator, no ambient interference or trace hooks.
  # A simple source witness for discarded callback results. Reject even
  # a trailing yield until the caller's use of its result is justified.
  def check(collector,iterator,sealed:false)
    pair = [collector,iterator].map { Prism.parse(_1) }
    return {keep:false,gap: :parse} unless pair.all? { _1.success? && _1.value.statements.body.size == 1 }
    d,it = pair.map { _1.value.statements.body.first }
    proof = shape(d)
    return {keep:false,gap: :collector} unless proof
    evidence = proof.merge(inputs:[collector,iterator].map { Digest::SHA256.hexdigest(_1) })
    gaps = []
    gaps << :inventory unless sealed
    if Prism::DefNode === it && !it.receiver && it.name == :each && !it.parameters &&
       Prism::StatementsNode === it.body && Prism::NilNode === it.body.body.last
      deliveries = it.body.body[0...-1]
      valid = !deliveries.empty? && deliveries.all? do |stmt|
        Prism::YieldNode === stmt && stmt.arguments&.arguments&.size == 1 &&
          Prism::StringNode === stmt.arguments.arguments.first
      end
    end
    gaps << :yield_or_result unless valid
    eq = Inference::Equation.new(valid ? ["::String"] : [],[],gaps)
    result = Inference::ResultGraph.new(element:eq).solve.fetch(:element)
    evidence.merge(keep:result.settled?,equation:eq.to_h)
  end
end

if $PROGRAM_NAME == __FILE__
  require "action_dispatch"
  file,line = ActionDispatch::Response.instance_method(:body_parts).source_location
  nodes = [Prism.parse_file(file).value]
  nodes.each { |node| nodes.concat(node.compact_child_nodes) }
  candidates = nodes.grep(Prism::DefNode).select { _1.location.start_line == line && _1.name == :body_parts }
  raise unless candidates.one?
  source = candidates.first.slice
  raise unless CaptureScan.scan(source)[:sites].first.first == :captured
  [
    ['def each; yield "ok"; nil; end',true,["ok"]],
    ['def each; yield "a"; yield "b"; nil; end',true,["a","b"]],
    ['def each; yield("ok") << :foreign; nil; end',false,["ok",:foreign]],
    ['def each; @result = yield "ok"; nil; end',false,["ok",:later]],
    ['def each(&cb); @cb = cb; cb.call("ok"); nil; end',false,["ok",:later]],
    ['def each; yield "ok"; yield false; nil; end',false,["ok",false]],
    ['def each; nil; end',false,[]]
  ].each do |iterator,keep,expected|
    decision = Collector.check(source,iterator,sealed:true)
    raise unless decision[:keep] == keep && !Collector.check(source,iterator)[:keep]
    stream = Class.new { class_eval(iterator) }.new
    response = ActionDispatch::Response.new(200,{},stream)
    got = response.body_parts
    stream.instance_variable_get(:@result)&.push(:later)
    stream.instance_variable_get(:@cb)&.call(:later)
    raise unless got == expected
    puts JSON.generate(decision.merge(path:file,line:,actual:got))
  end
end
