# Mark only immediate expressions. A descendant may have its own entry.
module Skip
  def self.children(n)
    case n
    when Prism::AndNode
      return [n.right] if [Prism::NilNode, Prism::FalseNode].include?(n.left.class)
    when Prism::OrNode
      return [n.right] if Prism::TrueNode === n.left
    when Prism::IfNode, Prism::UnlessNode
      pred = n.predicate
      return [] unless [Prism::TrueNode, Prism::NilNode, Prism::FalseNode].include?(pred.class)
      taken = (Prism::TrueNode === pred) != (Prism::UnlessNode === n)
      return n.statements&.body || [] unless taken
      other = Prism::IfNode === n ? n.subsequent : n.else_clause
      return other.statements&.body || [] if Prism::ElseNode === other
    end
    []
  end
end
