# frozen_string_literal: true
require_relative "spawn_fixed_point"

module RescuedBody
  module_function
  def derive(row)
    fn = row[:fn]
    body = fn.body
    return unless Prism::BeginNode === body && body.rescue_clause && !body.else_clause && !body.ensure_clause
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.drop(1).any? { |n| %i[def_node lambda_node retry_node redo_node ensure_node].include?(n.type) }
    return if nodes.grep(Prism::BlockNode).any? { |n| n.breadth_first_search { |c| Prism::ReturnNode === c } }
    paths = nodes.grep(Prism::ReturnNode).map { |n| [:early,n] }
    paths << [:normal,body.statements&.body&.last]
    clause = body.rescue_clause
    while clause
      paths << [clause.exceptions.map(&:slice),clause.statements&.body&.last]
      clause = clause.subsequent
    end
    results = paths.map do |kind,n|
      leaves = ShadowIndependence.exits(n) or return
      {kind:,leaves:}
    end
    types = results.flat_map { |r| r[:leaves].map(&:first) }.uniq
    row.except(:fn).merge(results:,types:,verified:false)
  end

  def assignment(row,known)
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body
    write = fn.body.body.last
    return unless Prism::InstanceVariableWriteNode === write
    call = write.value
    return unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver &&
      !call.safe_navigation? && !call.block && !call.attribute_write?
    target = known[[call.receiver.name.to_s,:singleton,call.name]] or return
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    early = nodes.grep(Prism::ReturnNode)
    return if early.any?(&:arguments) || nodes.grep(Prism::LambdaNode).any?
    writes = nodes.select { |n| n.type.to_s.start_with?("instance_variable_") && n.name == write.name &&
      !n.is_a?(Prism::InstanceVariableReadNode) }
    return unless writes == [write]
    types = target[:types].dup
    types |= ["nil"] if early.any? && types.none? { _1.end_with?("?") }
    row.except(:fn).merge(site:NormalTailGraph.site(row,call),field:write.name,types:,verified:false,
      early:early.map { _1.location.start_offset },target:,skipped:early.any? ? :previous_value : nil,
      requires:"exact singleton dispatch; no side effects on field except final assignment")
  end
end

module RescuedBody
  module_function
  def guarded_reads(writer,reader,rows,prior:)
    return [] unless writer[:key].take(2) == reader[:key].take(2)
    return [] if writer[:skipped] && prior != :absent
    return [] unless writer[:types].one? && writer[:types].first.match?(/\A::[A-Z]\w*\?\z/)
    klass = writer[:types].first.delete_suffix("?")
    src = File.read(writer[:path])
    return [] unless Digest::SHA256.hexdigest(src) == writer[:digest] && reader[:digest] == writer[:digest]
    cls = Prism.parse(src).value.statements.body.grep(Prism::ClassNode).find { _1.constant_path.slice == writer[:key].first }
    return [] unless cls
    hooks = cls.body.body.grep(Prism::CallNode)
    return [] if hooks.any? { _1.name.to_s.start_with?("skip_") }
    callback = hooks.find { |h| h.name == :before_action && !h.receiver && !h.block &&
      h.arguments&.arguments&.one? && h.arguments.arguments.first.slice == ":#{writer[:key].last}" }
    return [] unless callback
    fn = rows.fetch(reader[:key])[:fn]
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return [] if nodes.any? { |n| n.type.to_s.start_with?("instance_variable_") &&
      n.name == writer[:field] && !n.is_a?(Prism::InstanceVariableReadNode) }
    nodes.grep(Prism::IfNode).filter_map do |branch|
      pred = branch.predicate
      next unless Prism::InstanceVariableReadNode === pred && pred.name == writer[:field]
      op = branch.statements&.body&.first
      next unless Prism::CallNode === op && Prism::InstanceVariableReadNode === op.receiver &&
        op.receiver.name == pred.name
      target = rows[[klass.delete_prefix("::"),:instance,op.name]] or next
      {callback:callback.location.start_offset,writer:,reader:,prior:,condition:pred.location.start_offset,
        receiver:klass,send:op.location.start_offset,target:target.except(:fn),verified:false,
        requires:"only after callback on fresh controller; all other writers excluded through the guarded read"}
    end
  end
end
