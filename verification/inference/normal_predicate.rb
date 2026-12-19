# frozen_string_literal: true
require_relative "format_proof"

module NormalPredicate
  module_function

  def read(node,owner,&resolve)
    case node
    when Prism::OrNode, Prism::AndNode
      lhs = read(node.left,owner,&resolve) or return
      rhs = read(node.right,owner,&resolve) or return
      lhs + rhs
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === node.body && node.body.body.one?
      read(node.body.body.first,owner,&resolve)
    when Prism::CallNode
      return if node.safe_navigation? || node.arguments || node.block
      base = node.receiver
      return unless Prism::CallNode === base && !base.receiver && !base.arguments && !base.block
      rows = resolve.call(owner,base.name)
      return unless rows.any?
      types = rows.map { _1.fetch(:result) }.uniq
      return unless types.one?
      match = /\A(?:\()?((?:::[A-Z]\w*)+)(\?| \| nil\)?)?\z/.match(types.first) or return
      target = match[1]
      contracts = resolve.call(target,node.name)
      return unless contracts.any? && contracts.all? { _1.fetch(:result) == "bool" }
      [{line:node.location.start_line,column:node.location.start_character_column,
        receiver:rows,contracts:,nullable:!!match[2],send:node.name}]
    end
  end

  def derive(fn,owner,builder)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    sites = read(fn.body.body.first,owner) { |o,n| FormatProof.read(builder,o,n) }
    return unless sites && sites.size > 1
    {status: :conditional,result:"bool",sites:,
     assumptions:"complete receiver contracts, standard nil dispatch raises on unsupported messages, no replacement or nonlocal exits",
     excludes:"no claim of receiver safety or absence of exceptional executions"}
  rescue KeyError,RBS::BaseError
    nil
  end
end
