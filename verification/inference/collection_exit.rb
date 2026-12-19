# frozen_string_literal: true
require_relative "exit_ledger"

module CollectionExit
  module_function

  def call?(n, name)
    Prism::CallNode === n && n.name == name && !n.safe_navigation? && !n.block
  end

  def local?(n,name)
    Prism::LocalVariableReadNode === n && n.name == name
  end

  def derive(fn)
    return unless !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    node = fn.body.body.first
    node = node.receiver if call?(node,:uniq) && !node.arguments
    return unless Prism::CallNode === node && !node.arguments && !node.safe_navigation? &&
      Prism::BlockNode === node.block && Prism::StatementsNode === node.block.body
    return if fn.breadth_first_search { |n| [Prism::BreakNode,Prism::NextNode,Prism::ReturnNode,Prism::YieldNode].any? { _1 === n } }
    body = node.block.body.body
    if node.name == :map && fn.parameters&.rest && local?(node.receiver,fn.parameters.rest.name) &&
        body.one? && (Prism::InterpolatedStringNode === body.first || Prism::StringNode === body.first)
      return ["::Array[::String]",{line:node.location.start_line,premise:"fresh rest array, standard map and string interpolation, no early block exit"},"::Array[untyped]"]
    end
    return unless node.name == :filter_map && body.size == 2
    values = node.receiver
    return unless call?(values,:values) && !values.arguments
    read = values.receiver
    return unless call?(read,:[]) && read.arguments&.arguments&.one? && Prism::StringNode === read.arguments.arguments.first
    parse = read.receiver
    return unless call?(parse,:parse) && parse.receiver&.slice == "JSON" && parse.arguments&.arguments&.one? &&
      Prism::LocalVariableReadNode === parse.arguments.arguments.first
    assign,guard = body
    return unless Prism::LocalVariableWriteNode === assign && Prism::UnlessNode === guard && !guard.else_clause &&
      guard.statements&.body&.one? && local?(guard.statements.body.first,assign.name)
    comparison = guard.predicate
    return unless call?(comparison,:==) && local?(comparison.receiver,assign.name) &&
      comparison.arguments&.arguments&.one? && Prism::CallNode === comparison.arguments.arguments.first
    origin = assign.value
    return unless call?(origin,:origin) && !origin.arguments
    join = origin.receiver
    return unless call?(join,:join) && join.receiver&.slice == "URI" && join.arguments&.arguments&.size == 2 &&
      join.arguments.arguments.all? { Prism::LocalVariableReadNode === _1 || Prism::CallNode === _1 }
    ["::Array[::String]",{line:node.location.start_line,premise:"standard JSON defaults and Hash values, normal HTTP(S) URI origin returns String, no local mutation during equality, filter_map drops nil, standard uniq"}]
  end
end

if $PROGRAM_NAME == __FILE__
  ExitLedger.run(ARGV,"app/",scope:[Prism::ClassNode,Prism::ModuleNode]) { |fn| CollectionExit.derive(fn) }
end
