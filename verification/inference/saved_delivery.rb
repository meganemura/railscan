# frozen_string_literal: true
module SavedDelivery
  module_function

  def unwrap(n)
    while Prism::ParenthesesNode === n && Prism::StatementsNode === n.body && n.body.body.one?
      n = n.body.body.first
    end
    n
  end

  # Only the left operand of && executes unconditionally. If ! rejects
  # the conjunction by returning, continuation also implies non-nil.
  def guarding(body,write)
    body.body.grep(Prism::IfNode).find do |branch|
      neg = branch.predicate
      next unless !branch.subsequent && branch.statements&.body&.one? &&
        Prism::ReturnNode === branch.statements.body.first && Prism::CallNode === neg &&
        neg.name == :! && !neg.arguments && !neg.block && !neg.safe_navigation?
      expr = unwrap(neg.receiver)
      expr = unwrap(expr.left) while Prism::AndNode === expr
      expr.equal?(write)
    end
  end

  def same_storage?(raw,model)
    return false unless raw.is_a?(String)
    t = RBS::Parser.parse_type(raw)
    parts = RBS::Types::Union === t ? t.types : [t]
    parts = parts.reject { _1.to_s == "nil" }
    parts.any? && parts.all? do |part|
      part.to_s == model || (RBS::Types::Intersection === part &&
        part.types.map(&:to_s).sort == [model,"#{model}::_Unsaved"])
    end
  rescue RBS::ParsingError
    false
  end

  def origin(flow,call,positions)
    return unless call.arguments.size == 1 && call.arguments.first.first == "ivar"
    matches = flow.rows.select do |row|
      node = row[:node]
      row[:path] == call.path && row[:site].first <= call.line && node.location.end_line >= call.line
    end
    return unless matches.one?
    row = matches.first
    b = row[:node].body
    return unless Prism::StatementsNode === b
    tree = [b]
    tree.each { tree.concat(_1.compact_child_nodes) }
    sends = tree.grep(Prism::CallNode).select { _1.name == :perform_later && _1.location.start_line == call.line }
    return unless sends.one?
    send = sends.first
    return unless send.arguments&.arguments&.one? && !send.block && !send.safe_navigation?
    arg = send.arguments.arguments.first
    return unless Prism::InstanceVariableReadNode === arg
    writes = tree.select { _1.respond_to?(:name) && _1.name == arg.name && !(Prism::InstanceVariableReadNode === _1) }
    return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first
    guard = guarding(b,writes.first) if ENV["GUARDED_SAVE"] == "1"
    anchor = guard || writes.first
    return unless b.body.include?(anchor)
    return if tree.grep(Prism::CallNode).any? { [:instance_variable_set,:remove_instance_variable,:eval].include?(_1.name) }
    rhs = writes.first.value
    return unless Prism::CallNode === rhs && !rhs.safe_navigation? && !rhs.block
    association = nil
    lookup = nil
    if rhs.name == :new && Prism::ConstantReadNode === rhs.receiver
      model = "::#{rhs.receiver.name}"
      return unless flow.models.include?(model) && ArrayReader.reached?(positions,row[:path],rhs,"#{model}.new")
    elsif guard && !rhs.receiver && !rhs.arguments
      owner = row[:key].first
      key = [owner,:instance,rhs.name]
      targets = flow.rows.select { _1[:key] == key }
      return unless targets.one? && targets.first[:types]&.size == 1
      decl = "#{owner}##{rhs.name}"
      return unless ArrayReader.reached?(positions,row[:path],rhs,decl)
      type = targets.first[:types].last
      model = flow.models.find { |m| [m,"#{m} | nil","(#{m} | nil)","#{m}?"].include?(type) }
      return unless model
      lookup = {decl:,type:,callee:targets.first.values_at(:path,:sha,:site),guard:guard.slice}
    elsif ENV["SAVED_ASSOCIATION"] == "1" && [:build,:new].include?(rhs.name)
      recv = rhs.receiver
      return unless Prism::CallNode === recv && !recv.arguments && !recv.block && !recv.safe_navigation?
      candidates = flow.facts.fetch("models").flat_map do |m|
        m.fetch("associations",[]).filter_map do |a|
          next unless a["name"] == recv.name.to_s && a["macro"] == "has_many" && a["collection"] &&
            !a["held"] && !a["scoped"] && !a["defaulted"] && a["model"]
          reader = "::#{m['name']}##{recv.name}"
          builder = "::#{a['model']}::ActiveRecord_Associations_CollectionProxy##{rhs.name}"
          next unless ArrayReader.reached?(positions,row[:path],recv,reader) &&
            ArrayReader.reached?(positions,row[:path],rhs,builder)
          {fact:a,reader:,builder:}
        end
      end
      return unless candidates.one?
      association = candidates.first
      model = "::#{association[:fact]['model']}"
      return unless flow.models.include?(model)
      loc = rhs.location
      exact = positions.select do |(path,start,finish,method),kind,decls,_|
        path == row[:path] && method == rhs.name.to_s && kind == "typed" && decls == [association[:builder]] &&
          start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
          finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
      end
      return unless exact.one? && [model,"(#{model} & #{model}::_Unsaved)"].include?(exact.first.last)
      association[:call] = exact.first
    else
      return
    end
    branch = b.body.grep(Prism::IfNode).find { _1.statements&.body&.include?(send) }
    return unless branch && b.body.index(anchor) < b.body.index(branch)
    pred = branch.predicate
    if ENV["GUARDED_SAVE"] == "1"
      pred = unwrap(pred)
      pred = unwrap(pred.right) while Prism::AndNode === pred
    end
    return unless Prism::CallNode === pred && pred.name == :save && !pred.arguments && !pred.block &&
      !pred.safe_navigation? && Prism::InstanceVariableReadNode === pred.receiver && pred.receiver.name == arg.name
    raw = call.arguments.first.last
    return unless same_storage?(raw,model)
    {model:,raw:,association:,lookup:,source:row.values_at(:path,:sha,:site),sites:[rhs,pred,send].map { [_1.location.start_offset,_1.slice] },
      requires:"ordinary model constructor and successful ActiveRecord save, no hidden rebinding, delivery after commit; storage stays nullable"}
  end
end
