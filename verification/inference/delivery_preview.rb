# frozen_string_literal: true

# Propose only on the first pass. Never use an earlier preview as a root.
module DeliveryPreview
  module_function
  def proposal(call,flow,state,proof)
    return unless call.name == "perform_later" && call.arguments == [["send","untyped"]] &&
      call.keywords.empty? && !call.spread
    jobs = flow.jobs.select { |_,job| job[:row][:path] == call.path &&
      job[:row][:node].location.start_line <= call.line && job[:row][:node].location.end_line >= call.line }
    return unless jobs.one?
    owner,job = jobs.first
    node = job[:row][:node]
    return unless Prism::StatementsNode === node.body
    sends = node.body.body.select { CountRegion.ordinary?(_1) && _1.name == :perform_later && _1.location.start_line == call.line }
    return unless sends.one?
    op = sends.first
    return unless Prism::ConstantReadNode === op.receiver && call.receiver_type == "singleton(::#{op.receiver.name})" &&
      op.arguments&.arguments&.one?
    head = op.arguments.arguments.first
    return unless CountRegion.ordinary?(head) && head.name == :first! && !head.arguments
    relation = head.receiver
    return unless CountRegion.ordinary?(relation) && !relation.arguments && Prism::LocalVariableReadNode === relation.receiver
    param = relation.receiver.name
    i = node.parameters.requireds.index { _1.name == param }
    return unless i && (type = state[[owner,:arg,i]])
    tree = [node.body]
    tree.each { tree.concat(_1.compact_child_nodes) }
    return if tree.any? { _1.respond_to?(:name) && _1.name == param && !(Prism::LocalVariableReadNode === _1) }
    model = flow.facts.fetch("models").select { "::#{_1["name"]}" == type }
    return unless model.one?
    refs = model.first["associations"].select { _1["name"] == relation.name.to_s }
    return unless refs.one? && refs.first["collection"] && !refs.first["held"] && refs.first["model"]
    result = "::#{refs.first["model"]}"
    return unless flow.models.include?(result)
    proof << {provisional:true,source:job[:row].values_at(:path,:sha,:site),input:[owner,i,type],call:call.to_h,association:refs.first}
    call.with(arguments:[["send",result]])
  end

  def close(flow,entries,positions,state,origins,proof)
    loop do
      changed = false
      entries = entries.map do |call|
        next call unless (candidate = proposal(call,flow,state,proof))
        changed = true
        candidate
      end
      break unless changed
      state,origins = flow.solve(entries,[],"state",positions)
    end
    [state,origins]
  end
end
