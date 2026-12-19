# frozen_string_literal: true
require_relative "option_phase"

module OptionStability
  module_function

  # No arbitrary calls, exceptional exits or escaping the receiver or its
  # argument before the last option write in this constructor fragment.
  def inspect_edge(source,edge,core)
    return unless core[:boot] && core[:boot] == edge[:boot] && core[:id] && core[:standard] == true &&
      edge[:sha] == Digest::SHA256.hexdigest(source)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    host = tree.value.statements.body.first
    return unless Prism::ClassNode === host && !host.superclass && Prism::StatementsNode === host.body
    members = host.body.body
    init = members.grep(Prism::DefNode).select { !_1.receiver && _1.name == :initialize }
    return unless init.one? && Prism::StatementsNode === init.first.body
    params = init.first.parameters
    return unless params && params.compact_child_nodes.one? && Prism::RequiredParameterNode === params.requireds.first
    input = params.requireds.first.name
    writes = init.first.body.body
    matches = writes.map do |write|
      return unless Prism::InstanceVariableWriteNode === write
      match = OptionDomain.match(write) or return
      return unless match[:input].first == input
      match
    end
    return unless matches.map { _1[:field] }.uniq.size == matches.size
    call = tree.value.breadth_first_search do |node|
      Prism::CallNode === node && node.location.start_offset == edge[:start] && node.location.end_offset == edge[:end]
    end
    return unless call
    factory = call.receiver
    if edge[:allocation] && Prism::LocalVariableReadNode === factory
      factory = tree.value.breadth_first_search { |n| Prism::CallNode === n && n.name == :new && n.location.start_offset == edge[:allocation] }
    end
    return unless Prism::CallNode === factory && factory.name == :new &&
      factory.arguments&.arguments&.one?
    arg = factory.arguments.arguments.first
    key = matches.find { _1[:field] == :"@#{call.name}" }&.dig(:input,1) or return
    origin = OptionPhase.literal(arg,key) or return
    fact = edge.merge(origin:,lookup_id:"Hash#[]",stable:[0,key],literal_unchanged:true,
      intrinsics:true,stability:{core:,writes:matches,rule:"fresh literal with no intervening effect or escape"})
    fact if OptionPhase.derive(source,core[:boot],fact)
  end
end
