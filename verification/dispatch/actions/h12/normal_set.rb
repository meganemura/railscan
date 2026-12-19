require "prism"
# Inputs are reviewed normal result sets per expression, never guessed by suffix.
class NormalSet
  FALSY=%i[nil false].freeze
  def initialize(&oracle)
    @oracle=oracle
  end

  def body(node)
    exits=[]
    node.breadth_first_search do |child|
      if Prism::ReturnNode===child
        args=child.arguments&.arguments || []
        exits |= args.empty? ? [:nil] : args.one? ? value(args.first) : [:unknown]
      end
      if [Prism::BeginNode,Prism::DefNode,Prism::BreakNode,Prism::LambdaNode].any?{|k|k===child}
        exits |= [:unknown]
      end
      false
    end
    value(node) | exits
  end

  def value(n)
    case n
    when nil,Prism::NilNode then [:nil]
    when Prism::FalseNode then [:false]
    when Prism::TrueNode then [:true]
    when Prism::ReturnNode then []
    when Prism::StatementsNode then value(n.body.last)
    when Prism::ParenthesesNode then value(n.body)
    when Prism::ElseNode then value(n.statements)
    when Prism::IfNode then value(n.statements) | value(n.subsequent)
    when Prism::UnlessNode then value(n.statements) | value(n.else_clause)
    when Prism::AndNode
      left=value(n.left)
      left |= FALSY if left.include?(:unknown)
      (left & FALSY) | ((left-FALSY).empty? ? [] : value(n.right))
    when Prism::OrNode
      left=value(n.left)
      left |= FALSY if left.include?(:unknown)
      (left-FALSY) | ((left & FALSY).empty? ? [] : value(n.right))
    else
      tags=@oracle.call(n) || [:unknown]
      Prism::CallNode===n && n.safe_navigation? ? tags | [:nil] : tags
    end
  end
end
