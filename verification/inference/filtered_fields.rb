# frozen_string_literal: true
require_relative "permit_channel"

require_relative "numeric_boundary"
module FilteredFields
  module_function

  def read(node,arg)
    return unless Prism::CallNode === node && !node.block && !node.safe_navigation? && node.name == :[] &&
      Prism::LocalVariableReadNode === node.receiver && node.receiver.name == arg &&
      node.arguments&.arguments&.one? && Prism::SymbolNode === node.arguments.arguments.first
    node.arguments.arguments.first.unescaped
  end

  def choice(write,arg)
    branch = write.value
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
    guard = branch.predicate
    return unless Prism::CallNode === guard && !guard.block && !guard.safe_navigation? &&
      guard.name == :include? && Prism::ArrayNode === guard.receiver && guard.arguments&.arguments&.one?
    list = guard.receiver.elements
    return unless list.any? && list.all? { Prism::StringNode === _1 }
    key = read(guard.arguments.arguments.first,arg) or return
    return unless branch.statements&.body&.one? && branch.subsequent.statements&.body&.one?
    yes = branch.statements.body.first
    no = branch.subsequent.statements.body.first
    return unless Prism::SymbolNode === no && Prism::CallNode === yes && !yes.block && !yes.safe_navigation? &&
      yes.name == :to_sym && !yes.arguments && read(yes.receiver,arg) == key
    {at:write.location.start_offset,key:,guard:guard.message_loc.start_offset,
     convert:yes.message_loc.start_offset,options:list.map(&:unescaped),fallback:no.unescaped,
     type:"::Symbol?",requires:"stable duplicate reads, standard String equality and conversion, cold nil"}
  end

  def choices(source,arg)
    tree = Prism.parse(source)
    return {} unless tree.success? && tree.value.statements.body.one?
    klass = tree.value.statements.body.first
    return {} unless Prism::ClassNode === klass && Prism::StatementsNode === klass.body
    init = klass.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name == :initialize }
    return {} unless init.one? && Prism::StatementsNode === init.first.body &&
      init.first.parameters&.requireds&.first&.name == arg
    return {} unless PermitChannel.writes(init.first.body,arg).empty?
    writes = init.first.body.body.grep(Prism::InstanceVariableWriteNode)
    writes.each_with_object({}) do |write,out|
      next unless PermitChannel.writes(tree.value,write.name) == [write.location.start_offset]
      proof = choice(write,arg)
      out[write.name] = proof if proof
    end
  end

  # An input profile is additional evidence. The permit table alone admits
  # Numeric subclasses with arbitrary overrides of to_i.
  def numeric(source,channel,profile,env)
    return {} unless channel[:source] == Digest::SHA256.hexdigest(source) &&
      channel[:status] == :conditional && profile[:closed] && profile[:boot] == channel[:boot]
    entries = profile[:entries]
    return {} unless entries.keys.sort == profile[:expected].sort && entries.key?("missing") &&
      entries["missing"][:type] == "::NilClass"
    _,proofs = NumericBoundary.conversions(channel[:boot],env,entries)
    return {} unless proofs
    cls = Prism.parse(source).value.statements.body.first
    init = cls.body.body.grep(Prism::DefNode).find { _1.name == :initialize }
    return {} unless PermitChannel.writes(init.body,channel[:argument]).empty?
    init.body.body.each_cons(2).each_with_object({}) do |(write,fallback),out|
      next unless Prism::InstanceVariableWriteNode === write && NumericBoundary.integer_reset?(write,fallback)
      call = write.value
      next unless Prism::CallNode === call && call.name == :to_i && !call.block && !call.safe_navigation? && !call.arguments
      key = read(call.receiver,channel[:argument])
      next unless key && profile[:key] == key && channel[:edges].all? { !_1[:filter] || _1[:filters].include?(key) }
      offsets = [write.location.start_offset,fallback.statements.body.first.location.start_offset]
      next unless PermitChannel.writes(cls,write.name) == offsets
      out[write.name] = {at:call.message_loc.start_offset,reset:fallback.location.start_offset,key:,
        proofs:,profile:,type:"::Integer?",requires:"exact input profile, ordinary conversion on normal exit, all writes, cold nil"}
    end
  end
end
