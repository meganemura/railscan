# frozen_string_literal: true
require "prism"
require "digest"

module GuardNil
  module_function

  # Values of non-final expressions are discarded. Unknown calls may raise.
  # A return nested in any expression would bypass the final guard.
  def derive(fn,boot:,raises:)
    return unless boot && Prism::StatementsNode === fn.body && !fn.receiver
    last = fn.body.body.last
    return unless (Prism::IfNode === last && !last.subsequent) ||
      (Prism::UnlessNode === last && !last.else_clause)
    return unless last.statements&.body&.any?
    tail = last.statements.body.last
    return unless Prism::CallNode === tail && !tail.receiver && tail.name == :raise && !tail.block
    position = tail.location.start_offset
    fact = raises[position]
    return unless fact && fact[:boot] == boot && fact[:owners] == ["Kernel"] &&
      fact[:hold] == [] && fact[:sha] == Digest::SHA256.hexdigest(fn.slice)
    returns = []
    invalid = fn.breadth_first_search do |n|
      if Prism::ReturnNode === n
        returns << n.location.start_offset
        !n.arguments.nil?
      else
        !n.equal?(fn) && %i[block_node lambda_node begin_node def_node yield_node rescue_modifier_node].include?(n.type)
      end
    end
    return if invalid
    {type:"nil",boot:,source:fact[:sha],returns:,implicit:last.location.start_offset,
      exception:[position,fact],verified:false,
      requires:"same loaded source and dispatch, Kernel#raise never returns, normal exits only"}
  end
end
