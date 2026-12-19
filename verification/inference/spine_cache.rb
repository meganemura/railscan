# frozen_string_literal: true
require_relative "spine_exits"

module SpineCache
  module_function

  # A normal non-nil memo read needs every producer, including direct
  # writes outside the reader. Keep nil in storage until the first read.
  def derive(source,proof,reader,extra={})
    return unless proof && proof[:spine][:source] == Digest::SHA256.hexdigest(source)
    cls = Prism.parse(source).value.statements.body.first
    defs = cls.body.body.grep(Prism::DefNode).reject(&:receiver).to_h { [_1.name,_1] }
    body = defs[reader]&.body
    return unless Prism::StatementsNode === body && body.body.one?
    memo = body.body.first
    return unless Prism::InstanceVariableOrWriteNode === memo && memo.name == proof[:helper][1]
    nodes = SpineExits.subtree(cls)
    return if nodes.grep(Prism::CallNode).any? { %i[instance_variable_set remove_instance_variable attr_accessor attr_writer eval class_eval instance_eval].include?(_1.name) }
    rel = proof[:helper].last
    source_method = proof[:spine][:method]
    facts = {source_method=>proof[:normal]}
    extra.each do |key,edge|
      return unless defs.key?(key) && !facts.key?(key) && edge[:source] == proof[:spine][:source] &&
        edge[:id] && edge[:values].any? && (edge[:values] - rel).empty?
      facts[key] = edge[:values]
    end
    seen = []
    evaluate = lambda do |n|
      case n
      when Prism::ParenthesesNode
        evaluate.call(n.body)
      when Prism::StatementsNode
        evaluate.call(n.body.first) if n.body.one?
      when Prism::InstanceVariableWriteNode
        evaluate.call(n.value) if n.name == memo.name
      when Prism::CallNode
        next unless RelationSpine.ordinary?(n) && !n.arguments
        if n.name == :none && RelationSpine.ordinary?(n.receiver) && !n.receiver.receiver &&
            !n.receiver.arguments && n.receiver.name == proof[:selector].first
          next rel
        end
        next if n.receiver || seen.include?(n.name)
        next facts[n.name] if facts.key?(n.name)
        fn = defs[n.name]
        next unless fn && !fn.parameters && Prism::StatementsNode === fn.body
        seen << n.name
        last = fn.body.body.last
        next unless Prism::IfNode === last && Prism::ElseNode === last.subsequent
        prefix = fn.body.body[0...-1]
        next unless prefix.all? { Prism::IfNode === _1 && !_1.subsequent && _1.statements&.body&.one? && Prism::ReturnNode === _1.statements.body.first }
        returns = SpineExits.subtree(fn.body).grep(Prism::ReturnNode)
        next unless returns.size == prefix.size && returns.all? { _1.arguments&.arguments&.one? }
        arms = [last.statements,last.subsequent.statements]+returns.map { _1.arguments.arguments.first }
        values = arms.map { evaluate.call(_1) }
        seen.pop
        facts[n.name] = values.flatten.uniq if values.all?
      end
    end
    writes = []
    nodes.each do |node|
      next unless node.type.to_s.start_with?("instance_variable_") && node.name == memo.name
      next if Prism::InstanceVariableReadNode === node
      return unless node.equal?(memo) || Prism::InstanceVariableWriteNode === node
      return if node.equal?(memo) && Prism::NilNode === node.value
      values = Prism::NilNode === node.value ? [] : evaluate.call(node.value)
      return unless values
      writes << [node.location.start_offset,values]
    end
    values = writes.flat_map(&:last).uniq.sort
    return if values.empty?
    {status: :conditional,proof:,extra:,facts:,reader:,field:memo.name,writes:,values:,storage:values+["nil"],
     requires:"all writers in one class, no external mutation, exact calls, all successful producers truthy"}
  end
end
