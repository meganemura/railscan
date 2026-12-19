# frozen_string_literal: true
require_relative "view_default"
require_relative "identity_exit"

module IdentityYield
  module_function

  # The element belongs to one allocation. Other calls to the constructor
  # or mapper need not share this type.
  def derive(source,owner,element)
    tree = Prism.parse(source)
    return unless tree.success? && element && element != "untyped"
    classes = tree.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }
    return unless classes.one?
    methods = classes.first.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    return unless methods.values.all?(&:one?)
    init = methods.dig(:initialize,0)
    each = methods.dig(:each,0)
    return unless init && each && !each.parameters && Prism::StatementsNode === each.body &&
      Prism::StatementsNode === init.body && init.parameters&.requireds&.first
    entry = init.body.body.first
    return unless Prism::InstanceVariableWriteNode === entry && IdentityExit.same?(entry.value,init.parameters.requireds.first.name)
    return unless ViewDefault.field_writes(classes.first,entry.name) == [entry]
    statements = each.body.body
    return unless statements.size == 3
    guard,mark,loop_call = statements
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one? &&
      Prism::InstanceVariableReadNode === guard.predicate && Prism::InstanceVariableWriteNode === mark &&
      mark.name == guard.predicate.name && Prism::TrueNode === mark.value
    stop = guard.statements.body.first
    return unless ViewDefault.plain(stop,:raise) && !stop.receiver && stop.arguments&.arguments&.one? &&
      Prism::ConstantReadNode === stop.arguments.arguments.first
    return unless ViewDefault.plain_iteration?(loop_call) && Prism::InstanceVariableReadNode === loop_call.receiver &&
      loop_call.receiver.name == entry.name
    block = loop_call.block
    params = block.parameters
    return unless Prism::BlockParametersNode === params && params.locals.empty? &&
      params.parameters&.requireds&.one? && params.parameters.compact_child_nodes == params.parameters.requireds &&
      Prism::StatementsNode === block.body && block.body.body.one?
    emit = block.body.body.first
    return unless Prism::YieldNode === emit && emit.arguments&.arguments&.one?
    call = emit.arguments.arguments.first
    return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one? &&
      IdentityExit.same?(call.arguments.arguments.first,params.parameters.requireds.first.name)
    mapper = methods.dig(call.name,0) or return
    paths = IdentityExit.exits(mapper) or return
    {source:Digest::SHA256.hexdigest(source),owner:,input:element,yielded:element,mapper:call.name,
     paths:,store:entry.location.start_offset,emit:emit.location.start_offset,
     exception:[stop.location.start_offset,stop.arguments.arguments.first.slice],
     requires:"allocation-specific first argument, stable storage, ordinary nil?, each and raise, exact mapper dispatch, successful yields only"}
  end
end
