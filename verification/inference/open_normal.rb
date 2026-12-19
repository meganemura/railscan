# frozen_string_literal: true
module OpenNormal
  module_function

  def solve(rows,positions)
    state = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name != :initialize && row[:types]&.last == "untyped"
      b = row[:node].body
      next unless Prism::StatementsNode === b && b.body.one?
      op = b.body.first
      sites = []
      type = if Prism::SymbolNode === op && op.unescaped.match?(/\A[a-zA-Z_]\w*\z/)
        ":#{op.unescaped}"
      elsif CountRegion.ordinary?(op) && op.attribute_write? && Prism::SelfNode === op.receiver &&
          op.arguments&.arguments&.one?
        rhs = op.arguments.arguments.first
        next unless Prism::OrNode === rhs && Prism::IntegerNode === rhs.right
        conv = rhs.left
        next unless CountRegion.ordinary?(conv) && !conv.receiver && conv.name == :Integer
        args = conv.arguments&.arguments
        next unless args&.size == 2 && Prism::LocalVariableReadNode === args.first && Prism::KeywordHashNode === args.last
        pair = args.last.elements.first
        next unless args.last.elements.one? && Prism::AssocNode === pair &&
          Prism::SymbolNode === pair.key && pair.key.unescaped == "exception" && Prism::FalseNode === pair.value
        call = ConstructorBranches.hit(positions,row,conv,"Integer","::Kernel#Integer")
        next unless call && call.last == "(::Integer | nil)"
        sites << call
        "::Integer"
      end
      next unless type
      key = [owner,:return,name]
      state[key] = type
      proof << {key:,source:row.values_at(:path,:sha,:site),expression:op.slice,sites:,type:,
        requires:"normal completion; literal symbol identity or assignment returns RHS, Kernel.Integer with exception false yields Integer or nil; no caller closure"}
    end
    [state,proof]
  end
end
