# Bound VM classes of normally completed receiver expressions. No local
# reads: a binding retained by a callback can change a seemingly final local.
module Value
  def self.classes(n)
    case n
    when Prism::NilNode then [:nil]
    when Prism::FalseNode then [:false]
    when Prism::TrueNode then [:true]
    when Prism::ArrayNode then [:array]
    when Prism::HashNode then [:hash]
    when Prism::IntegerNode then [:integer]
    when Prism::FloatNode then [:float]
    when Prism::StringNode, Prism::InterpolatedStringNode then [:string]
    when Prism::SymbolNode, Prism::InterpolatedSymbolNode then [:symbol]
    when Prism::LocalVariableWriteNode then classes(n.value)
    when Prism::ParenthesesNode then n.body ? classes(n.body) : [:nil]
    when Prism::StatementsNode then classes(n.body.last)
    when Prism::IfNode, Prism::UnlessNode
      other = Prism::IfNode === n ? n.subsequent : n.else_clause
      left = n.statements ? classes(n.statements) : [:nil]
      right = other ? classes(other) : [:nil]
      left | right if left && right
    when Prism::ElseNode then n.statements ? classes(n.statements) : [:nil]
    when Prism::OrNode, Prism::AndNode
      left = classes(n.left)
      return unless left
      stop, go = left.partition { |k| [:false, :nil].include?(k) == (Prism::AndNode === n) }
      return stop if go.empty?
      right = classes(n.right)
      stop | right if right
    end
  end
end
