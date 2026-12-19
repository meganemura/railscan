# frozen_string_literal: true
require_relative "write_effect"
require_relative "spine_exits"

module WriteContinuation
  module_function

  # The taken edge alone can retain a truthy ordinary Relation#none
  # across a memo read. The bypass edge still needs the full producer.
  def derive(source,client,proof)
    return unless proof && proof[:source] == Digest::SHA256.hexdigest(source)
    exit = proof[:exit] or return
    return unless exit.dig(:spine,:source) == proof[:source]
    field = exit[:helper][1]
    fact = proof[:effects][field] or return
    return unless fact[:type] == proof[:normal].join(" | ")
    receiver = Prism.parse(source).value.statements.body.first
    defs = receiver.body.body.grep(Prism::DefNode).reject(&:receiver)
    tree = Prism.parse(client)
    return unless tree.success?
    hits = WriteEffect.sites(client,proof,external:true)
    WriteEffect.nodes(tree.value).grep(Prism::DefNode).flat_map do |fn|
      next [] unless Prism::StatementsNode === fn.body
      fn.body.body.each_cons(2).filter_map do |guard,store|
        next unless Prism::IfNode === guard && !guard.subsequent && guard.statements &&
          Prism::InstanceVariableWriteNode === store
        write = guard.statements.body.last
        next unless Prism::CallNode === write
        hit = hits.find { _1[:offset] == write.message_loc.start_offset } or next
        call = store.value
        next unless RelationSpine.ordinary?(call) && !call.arguments &&
          Prism::InstanceVariableReadNode === call.receiver && call.receiver.slice == hit[:receiver]
        readers = defs.select { _1.name == call.name }
        next unless readers.one? && !readers.first.parameters
        body = readers.first.body
        next unless Prism::StatementsNode === body && body.body.one?
        memo = body.body.first
        next unless Prism::InstanceVariableOrWriteNode === memo && memo.name == field
        {status: :conditional,source:proof[:source],client:hit[:source],method:fn.name,
          taken:guard.predicate.location.start_offset,writer:hit[:offset],memo:memo.location.start_offset,
          read:call.message_loc.start_offset,target:[store.name,store.location.start_offset],
          type:fact[:type],skipped:memo.value.slice,bypass: :open,
          requires:"all helper and exit premises, truthy ordinary none result, same stable receiver, exact memo dispatch"}
      end
    end
  end
end

module WriteContinuation
  # Join every syntactic assignment in the controller. An empty literal
  # witnesses a zero-length tuple at assignment, never an element type.
  def self.storage(source,client,proof,cache)
    return unless cache && cache[:proof] == proof[:exit] && cache[:field] == proof[:exit][:helper][1]
    edges = derive(source,client,proof)
    return unless edges&.one?
    edge = edges.first
    return unless (proof[:normal]-cache[:values]).empty?
    tree = Prism.parse(client).value
    return unless tree.statements.body.one? && Prism::ClassNode === tree.statements.body.first
    nodes = WriteEffect.nodes(tree)
    return unless nodes.grep(Prism::ClassNode).one? && nodes.grep(Prism::ModuleNode).empty?
    return if nodes.grep(Prism::CallNode).any? { %i[instance_variable_set remove_instance_variable attr_writer attr_accessor eval class_eval instance_eval].include?(_1.name) }
    field,offset = edge[:target]
    return if nodes.grep(Prism::InstanceVariableReadNode).any? { _1.name == field }
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") && _1.name == field && !(Prism::InstanceVariableReadNode === _1) }
    facts = writes.map do |write|
      return unless Prism::InstanceVariableWriteNode === write
      rhs = write.value
      at = write.location.start_offset
      if at == offset
        return unless rhs.name == cache[:reader]
        {at:,types:cache[:values],taken:proof[:normal],bypass:cache[:values]}
      elsif Prism::ArrayNode === rhs && rhs.elements.empty?
        {at:,types:["[]"],requires:"fresh empty tuple remains unmodified"}
      elsif RelationSpine.ordinary?(rhs) && rhs.name == :new && Prism::ConstantReadNode === rhs.receiver
        {at:,types:["::#{rhs.receiver.name}"],requires:"exact constant and ordinary Class#new returning an instance"}
      else
        return
      end
    end
    return unless facts.one? { _1[:at] == offset }
    types = (facts.flat_map { _1[:types] } + ["nil"]).uniq.sort
    {field:,types:,facts:,edge:,cache:,status: :conditional,
      requires:"complete controller writers including callbacks and ancestors, no external mutations, all cache and constructor assumptions"}
  end
end
