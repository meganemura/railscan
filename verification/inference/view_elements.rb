# frozen_string_literal: true
require_relative "identity_yield"
require_relative "write_continuation"
require_relative "memo_yields"
require_relative "relation_rebinding"

module ViewElements
  module_function

  def derive(source,client,view,wrapper,cache,entry,action:,template:)
    yields = MemoYields.derive(cache,source,client,entry) or return
    key,_,at = yields[:guard]
    reader,tag = key
    holder = entry[:holder]
    exit = cache[:proof]
    effect = WriteEffect.summary(source,exit[:helper].first)
    proof = WriteEffect.with_exit(effect,exit) or return
    storage = WriteContinuation.storage(source,client,proof,cache) or return
    field = storage[:field]
    empty = ViewDefault.derive(source,client,view,action:,holder:,field:,reader:,template:) or return
    return unless storage[:facts].size == 3 && storage[:facts].any? { _1[:at] == empty[:empty] && _1[:types] == ["[]"] }
    controller = Prism.parse(client).value
    branch = WriteEffect.nodes(controller).grep(Prism::IfNode).find { _1.predicate.location.start_offset == at }
    return unless branch && Prism::ElseNode === branch.subsequent
    arm = branch.subsequent.statements
    return unless arm&.body&.one?
    write = arm.body.first
    return unless Prism::InstanceVariableWriteNode === write && write.name == field
    ctor = write.value
    return unless ViewDefault.plain(ctor,:new) && Prism::ConstantReadNode === ctor.receiver && ctor.arguments&.arguments&.size == 2
    input,user = ctor.arguments.arguments
    return unless ViewDefault.plain(input,cache[:reader]) && !input.arguments && Prism::InstanceVariableReadNode === input.receiver &&
      input.receiver.name == holder && Prism::InstanceVariableReadNode === user
    return unless storage[:edge][:target].last < at && storage[:edge][:method] == yields[:allocation][:caller]
    alternative = cache[:extra].values.first[:terminal]
    model = alternative[/\A(::\w+)::ActiveRecord_Relation\z/,1] or return
    forwarding = IdentityYield.derive(wrapper,ctor.receiver.slice,model) or return
    tree = WriteTemplate.syntax(view)
    guards = WriteEffect.nodes(tree).grep(Prism::IfNode).select do |guard|
      ViewDefault.guard(guard,holder,reader) == tag &&
        ViewDefault.guard(guard.subsequent,holder,reader) == empty[:default][:value]
    end
    return unless guards.one?
    yes = WriteEffect.nodes(guards.first.statements)
    no = WriteEffect.nodes(guards.first.subsequent.statements)
    uses = ->(nodes,line) { nodes.grep(Prism::InstanceVariableReadNode).find { _1.name == field && _1.location.start_line == line+1 } }
    collection = uses.call(yes,empty[:skipped]) or return
    iteration = uses.call(no,empty[:zero_yield]) or return
    renderer = yes.grep(Prism::CallNode).find do |n|
      next unless ViewDefault.plain(n,:render) && !n.receiver && n.arguments&.arguments&.one?
      kwargs = n.arguments.arguments.first
      next unless Prism::KeywordHashNode === kwargs && kwargs.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      pairs = kwargs.elements.to_h { [_1.key.unescaped,_1.value] }
      pairs.size == kwargs.elements.size && pairs.keys.sort == %w[as collection partial] &&
        pairs["collection"].equal?(collection) && Prism::StringNode === pairs["partial"] && Prism::SymbolNode === pairs["as"]
    end
    each = no.grep(Prism::CallNode).find { _1.receiver.equal?(iteration) }
    return unless renderer && ViewDefault.plain_iteration?(each)
    params = each.block.parameters
    return unless Prism::BlockParametersNode === params && params.parameters&.requireds&.one? &&
      params.parameters.compact_child_nodes == params.parameters.requireds
    opts = renderer.arguments.arguments.first.elements.to_h { [_1.key.unescaped,_1.value] }
    {status: :conditional,storage:,empty:,yields:,forwarding:,sites:[
      [empty[:skipped],opts["partial"].unescaped,opts["as"].unescaped,yields[:sites].first.last],
      [empty[:zero_yield],:each,params.parameters.requireds.first.name,forwarding[:yielded]]],
      requires:"all nested premises, normal rendering, stable holder through template and callbacks, no competing render entries"}
  end
end
