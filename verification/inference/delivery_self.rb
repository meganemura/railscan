# frozen_string_literal: true
module DeliverySelf
  module_function

  def resolve(call,rows,models,positions,proof)
    return call unless call.name == "perform_later" && call.arguments.size == 1 &&
      !call.spread && call.keywords.empty? && call.receiver_type&.start_with?("singleton(")
    candidates = rows.select { _1[:path] == call.path && _1[:node].location.start_line <= call.line &&
      _1[:node].location.end_line >= call.line }
    return call unless candidates.one?
    row = candidates.first
    owner,kind,_ = row[:key]
    return call unless kind == :instance && models.include?(owner)
    body = row[:node].body
    return call unless Prism::StatementsNode === body
    calls = body.body.filter_map do |n|
      if Prism::IfNode === n && n.statements&.body&.one?
        n = n.statements.body.first
      end
      n if CountRegion.ordinary?(n) && n.location.start_line == call.line && n.name == :perform_later
    end
    return call unless calls.one?
    op = calls.first
    return call unless Prism::ConstantReadNode === op.receiver &&
      call.receiver_type == "singleton(::#{op.receiver.name})" && op.arguments&.arguments&.one? &&
      Prism::SelfNode === op.arguments.arguments.first &&
      ArrayReader.reached?(positions,row[:path],op,"::ActiveJob::Enqueuing::ClassMethods#perform_later")
    return call unless call.arguments.first.last == "self"
    proof << {source:row.values_at(:key,:path,:sha,:site),position:op.location.start_offset,
      before:call.to_h,owner:,requires:"ordinary model instance self, persisted GlobalID on successful delivery"}
    call.with(arguments:[[call.arguments.first.first,owner]])
  end
end
