# frozen_string_literal: true
require_relative "format_proof"

# A receiver which may be nil still has an integer normal projection
# after subtraction. Do not narrow the receiver before the operation.
module NormalArithmetic
  module_function

  def expression(node,boot,sites,builder)
    case node
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === node.body && node.body.body.one?
      expression(node.body.body.first,boot,sites,builder)
    when Prism::IntegerNode
      {normal:"::Integer",literal:node.value,raises:[]}
    when Prism::CallNode
      return if node.block || node.safe_navigation?
      at = [node.location.start_offset,node.location.end_offset,node.name]
      if !node.receiver && !node.arguments
        witness = sites[at] or return
        return unless witness[:boot] == boot && witness[:complete] && witness[:id] &&
          %w[::Integer ::Integer?].include?(witness[:type])
        return {normal:witness[:type],at:,witness:,raises:[]}
      end
      return unless %i[+ - *].include?(node.name) && node.arguments&.arguments&.one?
      left = expression(node.receiver,boot,sites,builder) or return
      right = expression(node.arguments.arguments.first,boot,sites,builder) or return
      rows = FormatProof.read(builder,"::Integer",node.name)
      selected = rows.select { _1[:signature] == "(::Integer) -> ::Integer" }
      return unless selected.one? && rows.all? { _1[:signature].match?(/\A\(::(Integer|Float|Complex|Rational)\) -> ::\w+\z/) }
      errors = left[:raises]+right[:raises]
      errors << [at,"nil receiver","::NoMethodError"] if left[:normal].end_with?("?")
      errors << [at,"nil operand","::TypeError"] if right[:normal].end_with?("?")
      {normal:"::Integer",at:,left:,right:,declarations:rows,raises:errors}
    end
  end

  def argument(source,boot,site,sites,builder)
    tree = Prism.parse(source)
    return unless tree.success? && boot && site[:boot] == boot && site[:sha] == Digest::SHA256.hexdigest(source)
    call = tree.value.breadth_first_search do |node|
      Prism::CallNode === node && node.location.start_offset == site[:start] && node.location.end_offset == site[:end]
    end
    return unless call && !call.safe_navigation? && !call.block && call.arguments&.arguments&.one? && site[:target] && site[:complete]
    return unless sites.values.all? { _1[:sha] == site[:sha] }
    row = expression(call.arguments.arguments.first,boot,sites,builder) or return
    return unless row[:normal] == "::Integer"
    {status: :conditional,site:,row:,argument:row[:normal],
      premise:"normal edge to callee only, complete dispatch, stable core Integer arithmetic and nil behavior; never assert absence of exceptions"}
  rescue KeyError, RBS::BaseError
    nil
  end
end
