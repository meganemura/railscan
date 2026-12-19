# frozen_string_literal: true
require_relative "spine_cache"
require_relative "memo_discriminator"

# Keep alternatives separate until a consumer actually requests an element.
# Empty is an effect of a particular producer, not a type of a model.
module MemoYields
  module_function

  def derive(cache,source,client,entry)
    return unless entry[:closed] && entry[:stable] && entry[:standard] && entry[:boot] &&
      entry[:source] == Digest::SHA256.hexdigest(source) && entry[:client] == Digest::SHA256.hexdigest(client)
    proof = cache.fetch(:proof)
    return unless proof[:spine][:source] == entry[:source] && proof[:helper].last == entry[:none_targets]
    return unless cache[:extra].values.one?
    other = cache[:extra].values.first
    return unless other[:terminal] && other[:exits] && other[:source] == entry[:source]
    cls = Prism.parse(source).value.statements.body.first
    methods = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    reader = methods.find { _1.name == cache[:reader] }
    producer = reader.body.body.first.value
    return unless RelationSpine.ordinary?(producer) && !producer.receiver && !producer.arguments
    fn = methods.find { _1.name == producer.name }
    return unless fn && Prism::StatementsNode === fn.body
    last = fn.body.body.last
    key = discriminator(last.predicate) or return
    arms = [last.statements,last.subsequent.statements].map do |arm|
      n = arm.body.first
      return unless RelationSpine.ordinary?(n) && !n.receiver && !n.arguments
      n.name
    end
    return unless arms == [proof[:spine][:method],other[:id]]
    field = cache[:field]
    # The non-empty alternatives must enter storage only via the memo.
    writes = SpineExits.subtree(cls).select { |n| Prism::InstanceVariableWriteNode === n && n.name == field }
    return unless writes.all? do |w|
      n = w.value
      Prism::NilNode === n || (RelationSpine.ordinary?(n) && n.name == :none && !n.arguments &&
        RelationSpine.ordinary?(n.receiver) && !n.receiver.receiver && n.receiver.name == proof[:selector].first && !n.receiver.arguments)
    end
    branches = Prism.parse(client)
    return unless branches.success?
    matches = SpineExits.subtree(branches.value).grep(Prism::IfNode).select do |n|
      test = n.predicate
      discriminator(test) == key && Prism::InstanceVariableReadNode === test.receiver.receiver &&
        test.receiver.receiver.name == entry[:holder]
    end
    return unless matches.one? && !last.predicate.receiver.receiver
    branch = matches.first
    allocation = MemoDiscriminator.allocation(source,client,branch,key.first,entry[:holder]) or return
    calls = SpineExits.subtree(branch.statements).grep(Prism::CallNode).select do |n|
      read = n.receiver
      %i[map each].include?(n.name) && !n.safe_navigation? && !n.arguments && n.block &&
        RelationSpine.ordinary?(read) && !read.arguments && read.name == cache[:reader] &&
        Prism::InstanceVariableReadNode === read.receiver && read.receiver.name == entry[:holder]
    end
    return if calls.empty?
    element = proof[:spine][:normal][/\A::Array\[(::\w+)\]\z/,1] or return
    {status: :conditional,entry:,cache:,allocation:,guard:[key,last.predicate.location.start_offset,branch.predicate.location.start_offset],
     sites:calls.map { [_1.message_loc.start_offset,_1.name,element] }.sort,empty:proof[:helper].last,
     requires:"same holder and discriminator since memo creation, exact producer dispatch, none stays empty, standard iteration, no foreign writes or escaped mutations"}
  end

  def discriminator(node)
    return unless RelationSpine.ordinary?(node) && node.name == :== && node.arguments&.arguments&.one? &&
      Prism::SymbolNode === node.arguments.arguments.first && RelationSpine.ordinary?(node.receiver) && !node.receiver.arguments
    [node.receiver.name,node.arguments.arguments.first.unescaped]
  end
end
