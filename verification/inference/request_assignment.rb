# frozen_string_literal: true
require_relative "collector_exit"

# A request context is a finite set of alternatives supplied by the caller.
# Never extrapolate a context to other requests or an unrestricted action.
class RequestAssignment
  TYPES = %w[::String ::Integer ::Float ::ActionController::Parameters true false nil].freeze

  def supported?(type)
    return false unless String === type
    element = type
    while element.start_with?("::Array[") && element.end_with?("]")
      element = element[8...-1]
    end
    TYPES.include?(element)
  end

  def initialize(facts)
    @facts = facts
  end

  def call(owners,fn,node)
    return unless node.attribute_write? && !node.safe_navigation? && !node.block &&
      !node.name.eql?(:[]=) && node.arguments&.arguments&.one?
    rhs = node.arguments.arguments.first
    return unless Prism::CallNode === rhs && rhs.name == :[] && !rhs.block &&
      !rhs.safe_navigation? && rhs.arguments&.arguments&.one?
    key = rhs.arguments.arguments.first
    recv = rhs.receiver
    return unless Prism::SymbolNode === key && Prism::CallNode === recv && recv.name == :params &&
      !recv.arguments && !recv.receiver && !recv.block
    site = [owners, Digest::SHA256.hexdigest(fn.slice), rhs.location.start_offset,key.unescaped]
    fact = @facts[site] or return
    types = fact[:types]
    return unless fact[:complete] == true && fact[:context] && fact[:boot] &&
      fact[:dispatch] == %w[ActionController::StrongParameters#params ActionController::Parameters#[]] &&
      Array === types && !types.empty? && types.all? { supported?(_1) }
    {types:types.uniq.sort,status: :conditional,site:,fact:,writer:node.name,
     premises:"closed request alternatives at RHS evaluation, stable dispatch, normal writer completion; assignment returns RHS"}
  end
end
