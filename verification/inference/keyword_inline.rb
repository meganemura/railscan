# frozen_string_literal: true
require "prism"
module KeywordInline
  module_function

  def fields(node, nodes)
    return unless Prism::CallNode === node && node.name == :new && !node.block && !node.safe_navigation?
    return unless Prism::ConstantReadNode === node.receiver && node.arguments&.arguments&.one?
    keywords = node.arguments.arguments.first
    return unless Prism::KeywordHashNode === keywords && keywords.elements.one?
    splat = keywords.elements.first
    return unless Prism::AssocSplatNode === splat
    value = splat.value
    if Prism::LocalVariableReadNode === value
      # The only interval between a new hash and its use is a constant
      # lookup. This assumes a stable constant with no loading hooks.
      list = nodes.grep(Prism::StatementsNode).find { _1.body.last.equal?(node) }
      return unless list && list.body.size >= 2
      write = list.body[-2]
      return unless Prism::LocalVariableWriteNode === write && write.name == value.name && write.depth.zero? && value.depth.zero?
      value = write.value
    end
    record(value)
  end

  def record(value)
    if Prism::IfNode === value
      other = value.subsequent
      return unless Prism::ElseNode === other && value.statements&.body&.one? && other.statements&.body&.one?
      left = record(value.statements.body.first) or return
      right = record(other.statements.body.first) or return
      return unless left.keys.sort == right.keys.sort
      return left.merge(right) { |_,a,b| (a.split(" | ") + b.split(" | ")).uniq.sort.join(" | ") }
    end
    return unless Prism::HashNode === value
    found = {}
    value.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      key = pair.key.unescaped
      return unless key.match?(/\A[a-z_]\w*\z/) && !found.key?(key)
      found[key] = scalar(pair.value) or return
    end
    found unless found.empty?
  end
  def scalar(value)
    case value
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === value.body && value.body.body.one?
      scalar(value.body.body.first)
    when Prism::StringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::FloatNode then "::Float"
    when Prism::SymbolNode then "::Symbol"
    when Prism::IfNode
      other = value.subsequent
      return unless Prism::ElseNode === other && value.statements&.body&.one? && other.statements&.body&.one?
      left = scalar(value.statements.body.first) or return
      right = scalar(other.statements.body.first) or return
      (left.split(" | ") + right.split(" | ")).uniq.sort.join(" | ")
    end
  end
end
