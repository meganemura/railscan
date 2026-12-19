# frozen_string_literal: true
require_relative "fallback_guard"
require_relative "break_transfer"

module GuardTransport
  module_function
  def first(fn)
    node = fn.body.body[1]
    node = node.predicate if Prism::IfNode === node
    node if Prism::CallNode === node && !node.block && !node.safe_navigation?
  end

  def transfer(fn,proof,dispatch)
    return [] unless proof && proof[:after]&.any? && proof[:site] == FallbackGuard.pattern(fn)
    call = first(fn) or return []
    site = [proof[:site][:source],call.location.start_offset,call.name]
    target = dispatch[site]
    return [] unless target && target[:complete] == true && target[:dependencies]&.any?
    origin = proof[:site][:field]
    edge = {site:,target:,types:proof[:after],proof:,verified:false}
    if Prism::InstanceVariableReadNode === call.receiver && call.receiver.name == origin
      return [edge.merge(slot: :receiver,kind: :receiver)]
    end
    return [] unless Prism::ConstantReadNode === call.receiver && target[:constant] == call.receiver.name &&
      target[:preserves_lookup] == true && call.arguments
    slots = []
    call.arguments.arguments.each_with_index do |arg,index|
      if Prism::KeywordHashNode === arg
        return [] unless arg.elements.all? { |pair| Prism::AssocNode === pair && Prism::SymbolNode === pair.key }
        keys = arg.elements.map { _1.key.unescaped }
        return [] unless keys.uniq == keys
        arg.elements.each { |pair| slots << [pair.key.unescaped.to_sym,pair.value] }
      else
        return [] if Prism::SplatNode === arg
        slots << [index,arg]
      end
    end
    edges = []
    slots.each do |slot,value|
      if Prism::InstanceVariableReadNode === value && value.name == origin
        edges << edge.merge(slot:,kind: :argument)
      end
      break unless Prism::InstanceVariableReadNode === value || BreakTransfer.literal(value)
    end
    edges
  end

  def bind(fn,edge)
    return unless edge[:kind] == :argument
    return unless Prism::SelfNode === fn.receiver && fn.name == edge[:site].last
    params = fn.parameters or return
    return if params.rest || params.keyword_rest || params.posts.any? || params.block
    slot = edge[:slot]
    formal = Integer === slot ? params.requireds[slot] : params.keywords.find { _1.name == slot }
    return unless formal && formal.respond_to?(:name)
    {parameter:formal.name,position:formal.location.start_offset,source:Digest::SHA256.hexdigest(fn.slice),
      types:edge[:types],edge:,scope: :call,verified:false}
  end
end
