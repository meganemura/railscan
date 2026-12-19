# frozen_string_literal: true
require "prism"
require "digest"
require_relative "count_scope_graph"

# Track the model only, not row count, group, projection or successful SQL.
# A nested argument is an obligation. It must never replace the receiver.
module RelationSpine
  module_function

  def ordinary?(node)
    Prism::CallNode === node && !node.safe_navigation? && !node.block
  end

  def scope(index,model,call)
    return unless ordinary?(call)
    key = [model,call.name.to_s]
    definitions = index.fetch(key,[])
    return unless definitions.one?
    body,site,param = definitions.first
    args = call.arguments&.arguments || []
    return unless args.size == (param ? 1 : 0) && args.all? { Prism::InstanceVariableReadNode === _1 }
    steps = []
    while ordinary?(body)
      return unless %i[joins includes preload merge where order].include?(body.name) && body.arguments
      return if body.name == :merge && (!body.receiver || !body.arguments.arguments.one?)
      steps.unshift([body.name,body.message_loc.start_offset,body.arguments.slice])
      body = body.receiver
    end
    return unless body.nil? && steps.any?
    {key:,site:,param:,steps:,at:call.message_loc.start_offset}
  end

  def trace(source,method,index)
    parsed = Prism.parse(source)
    return unless parsed.success?
    fn = parsed.value.breadth_first_search { |n| Prism::DefNode === n && !n.receiver && n.name == method }
    return unless fn && Prism::StatementsNode === fn.body
    terminal = fn.body.body.last
    return unless ordinary?(terminal) && terminal.name == :to_a && !terminal.arguments
    tail = terminal.receiver
    return unless ordinary?(tail)
    pagination = []
    cursor = tail.receiver
    while ordinary?(cursor) && %i[limit offset].include?(cursor.name)
      return unless cursor.arguments&.arguments&.one?
      pagination.unshift([cursor.name,cursor.message_loc.start_offset,cursor.arguments.slice])
      cursor = cursor.receiver
    end
    return unless pagination.any? && Prism::LocalVariableReadNode === cursor
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes = nodes.select { |n| n.respond_to?(:name) && n.name == cursor.name && n.type.to_s.start_with?("local_variable_") && !(Prism::LocalVariableReadNode === n) }
    return unless writes.one? && Prism::LocalVariableWriteNode === writes.first && fn.body.body.include?(writes.first)
    seed = writes.first.value
    return unless ordinary?(seed) && Prism::ConstantReadNode === seed.receiver
    model = seed.receiver.slice
    first = scope(index,model,seed) or return
    last = scope(index,model,tail) or return
    uses = nodes.grep(Prism::LocalVariableReadNode).select { _1.name == cursor.name }
    effects = uses.reject { _1.equal?(cursor) }.map do |use|
      send = nodes.grep(Prism::CallNode).find { _1.receiver.equal?(use) }
      return unless ordinary?(send) && %i[merge! joins! order! dup].include?(send.name)
      [send.name,send.message_loc.start_offset,send.arguments&.slice]
    end
    {status: :source_candidate,source:Digest::SHA256.hexdigest(source),method:,first:,effects:,pagination:,last:,
     normal:"::Array[::#{model}]",at:terminal.message_loc.start_offset,
     requires:"pinned boot and exact scope dispatch, standard model-preserving APIs, normal arguments, no rebinding or extension; excludes all earlier exits"}
  end
end
