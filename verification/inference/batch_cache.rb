# frozen_string_literal: true
require_relative "batch_fold"

module BatchCache
  module_function

  def shape(klass,slot)
    return unless Prism::ClassNode === klass && Prism::StatementsNode === klass.body
    init = klass.body.body.grep(Prism::DefNode).select { _1.name == :initialize && !_1.receiver }
    return unless init.one? && Prism::StatementsNode === init.first.body
    constructor = [init.first]
    constructor.each { |n| constructor.concat(n.compact_child_nodes) }
    return if constructor.any? { Prism::ReturnNode === _1 }
    nodes = [klass]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    uses = nodes.select { _1.type.to_s.start_with?("instance_variable_") && _1.name == slot }
    reads,writes = uses.partition { Prism::InstanceVariableReadNode === _1 }
    return unless writes.size == 2 && writes.all? { Prism::InstanceVariableWriteNode === _1 }
    branch = init.first.body.body.last
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
    arms = [branch.statements,branch.subsequent.statements]
    return unless arms.all? { |arm| arm && (arm.body & writes).one? }
    empty,producer = writes.partition { BatchFold.empty?(_1.value) }
    return unless empty.one?
    call = producer.first.value
    return unless CountRegion.ordinary?(call) && Prism::ConstantReadNode === call.receiver
    lookups = nodes.grep(Prism::CallNode).select do |n|
      reads.include?(n.receiver) && n.name == :[] && n.arguments&.arguments&.one? && CountRegion.ordinary?(n)
    end
    return unless reads.any? && reads.size == lookups.size
    {call:,writes:,lookups:}
  end

  def derive(klass,slot,proof,rows)
    plan = shape(klass,slot) or return
    call = plan[:call]
    fact = proof[call.name] or return
    return unless fact[:model] == call.receiver.name.to_s && fact[:boot]
    target = TxNormal.match(call,rows,"::#{fact[:model]}.#{call.name}") or return
    {slot:,type:fact[:result],producer:fact,edge:target,sha:Digest::SHA256.hexdigest(klass.slice),
     writes:plan[:writes].map { _1.location.start_offset },reads:plan[:lookups].map { _1.location.start_offset },
     verified:false,requires:"completed constructor before reads, both branches exhaustive, closed writes across reopenings, mixins and subclasses, no reflective writes, alias mutation or early return"}
  end

  # Replay against the current model, source, and both dispatch tables.
  # A prior proof alone never licenses a downstream method signature.
  def entry(klass,fn,cache,methods,model,boot,producer_rows,rows)
    return unless boot && cache.dig(:producer,:boot) == boot
    slot = cache.fetch(:slot)
    plan = shape(klass,slot) or return
    name = plan[:call].name
    candidates = methods.select { _1.name == name && _1.receiver }
    return unless candidates.one?
    fresh = BatchFold.derive(candidates.first,model,producer_rows,boot) or return
    return unless derive(klass,slot,{name=>fresh},rows) == cache
    return unless klass.body.body.include?(fn) && !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    read = fn.body.body.first
    return unless plan[:lookups].include?(read)
    edge = TxNormal.match(read,rows,"::Hash#[]") or return
    value = RBS::Parser.parse_type(cache.fetch(:type)).args.last
    return unless RBS::Types::Record === value
    {result:"#{value}?",edge:,cache:,verified:false,requires:"standard nil default and no mutation through returned records"}
  end
end
