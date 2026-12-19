# frozen_string_literal: true
require "prism"
require "digest"
require_relative "result_graph"

# Resolve chains of nullable readers with lazy fallback. A tail call is
# required only if the current read may yield nil.
module ReaderCycle
  module_function

  def plain?(node)
    Prism::CallNode === node && !node.receiver && !node.arguments && !node.block
  end

  def equation(fn,hits)
    return if fn.receiver || fn.parameters || !fn.body.is_a?(Prism::StatementsNode)
    return unless fn.body.body.size == 3
    bind,guard,tail = fn.body.body
    return unless Prism::LocalVariableWriteNode === bind && plain?(bind.value)
    return unless Prism::UnlessNode === guard && !guard.else_clause && guard.statements&.body&.one?
    pred = guard.predicate
    return unless Prism::CallNode === pred && pred.name == :nil? && !pred.safe_navigation? && !pred.arguments && !pred.block
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
    return unless [pred.receiver,ret.arguments.arguments.first].all? { Prism::LocalVariableReadNode === _1 && _1.name == bind.name }
    return unless block_given? || plain?(tail)
    read = hits[bind.value.location.start_offset]
    return unless read && read[:reader] == bind.value.name
    type = read[:type]
    return unless type&.match?(/\A::(?:Integer|String)\??\z/)
    return yield(type,tail) if block_given?
    edge = hits[tail.location.start_offset]
    deps = []
    gaps = []
    if type.end_with?("?")
      if edge && edge[:targets] == [tail.name]
        deps << tail.name
      else
        gaps << [:dispatch,tail.location.start_offset]
      end
    end
    Inference::Equation.new([type.delete_suffix("?")],deps,gaps)
  end

  def solve(source,hits)
    tree = Prism.parse(source)
    raise unless tree.success?
    defs = tree.value.statements.body
    raise unless defs.all? { Prism::DefNode === _1 }
    graph = defs.group_by(&:name).transform_values do |group|
      (group.one? && equation(group.first,hits)) ||
        Inference::Equation.new([],[],[[:unsupported,group.first.name]])
    end
    {answers:Inference::ResultGraph.new(graph).solve,graph:,source:Digest::SHA256.hexdigest(source),hits:,
      requires:"complete unique dispatch in same owner, accurate read contracts including dirty nil, standard nil?, normal returns only",
      verified:false}
  end
end
