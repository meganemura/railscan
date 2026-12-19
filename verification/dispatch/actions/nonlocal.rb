# Optional interface to the synchronous Rails selection premise. Restrict
# this probe to actions containing explicit return within a format arm.
module Nonlocal
  def visit(n)
    return super unless Prism::CallNode === n && n.name == :respond_to && !n.receiver &&
      Prism::BlockNode === n.block && !n.arguments && !@simple && @expand && !@off.include?(:respond_to)
    list = n.block.parameters&.parameters
    return super unless list && list.compact_child_nodes.one? && list.requireds.one?
    parameter = list.requireds.first.name
    seen = []
    paths = []
    n.block.body.body.each do |stmt|
      if Prism::LocalVariableWriteNode === stmt && seen.empty? && stmt.name != parameter
        inspect_nested(stmt)
        next
      end
      throw :gap,"unknown format" unless Prism::CallNode === stmt &&
        Prism::LocalVariableReadNode === stmt.receiver && stmt.receiver.name == parameter &&
        !stmt.arguments && !stmt.safe_navigation? && [:html,:json].include?(stmt.name) &&
        Prism::BlockNode === stmt.block && !stmt.block.parameters && !seen.include?(stmt.name)
      seen << stmt.name
      exits = visit(stmt.block.body)
      @trace << ["synchronous format",stmt.name,stmt.location.start_line,exits.map(&:kind)]
      paths |= exits.map { _1.with(needs:_1.needs | ["respond_to/#{stmt.name}"]) }
    end
    throw :gap,"missing format" unless seen.sort == [:html,:json]
    paths
  end
end
class WithFormats < Exits
  prepend Nonlocal
end
