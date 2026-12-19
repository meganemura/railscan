# frozen_string_literal: true
require_relative "relation_spine"

module SpineExits
  module_function

  def subtree(node)
    tree = [node]
    tree.each { tree.concat(_1.compact_child_nodes) }
    tree
  end

  def join(source,spine)
    return unless spine && Digest::SHA256.hexdigest(source) == spine[:source]
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    methods = cls.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    return unless methods.values.all?(&:one?)
    lookup = ->(name) { methods.dig(name,0)&.body }
    body = lookup.call(spine[:method])
    return unless Prism::StatementsNode === body && body.body.last.message_loc.start_offset == spine[:at]
    nodes = subtree(body)
    return if nodes.any? { |n| %i[def_node lambda_node ensure_node rescue_node class_node module_node].include?(n.type) }
    exits = nodes.grep(Prism::ReturnNode)
    return if exits.empty?
    calls = exits.map do |exit|
      return unless exit.arguments&.arguments&.one?
      call = exit.arguments.arguments.first
      return unless RelationSpine.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one? &&
        Prism::StringNode === call.arguments.arguments.first
      call
    end
    return unless calls.map(&:name).uniq.one?
    helper = lookup.call(calls.first.name)
    return unless Prism::StatementsNode === helper && subtree(helper).grep(Prism::ReturnNode).empty?
    write = helper.body.last
    return unless Prism::InstanceVariableWriteNode === write
    empty = write.value
    return unless RelationSpine.ordinary?(empty) && empty.name == :none && !empty.arguments
    recv = empty.receiver
    return unless RelationSpine.ordinary?(recv) && !recv.receiver && !recv.arguments
    selector = lookup.call(recv.name)
    return unless Prism::StatementsNode === selector && selector.body.one?
    choice = selector.body.first
    return unless Prism::IfNode === choice && Prism::ElseNode === choice.subsequent &&
      subtree(choice).grep(Prism::ReturnNode).empty?
    names = [choice.statements,choice.subsequent.statements].map do |arm|
      return unless arm&.body&.one? && Prism::ConstantReadNode === arm.body.first
      arm.body.first.slice
    end
    relations = names.map { "::#{_1}::ActiveRecord_Relation" }.uniq.sort
    {status: :source_candidate,spine:,selector:[recv.name,choice.location.start_offset,names],
      helper:[calls.first.name,write.name,write.location.start_offset,relations],
      exits:calls.map { [_1.message_loc.start_offset,_1.name] }.sort,normal:(relations+[spine[:normal]]).uniq,
      requires:"exact helper and selector dispatch, no earlier helper exits, ordinary synchronous blocks, model constants and generated none contracts at every target"}
  end
end
