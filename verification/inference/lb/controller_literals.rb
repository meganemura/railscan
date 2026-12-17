# frozen_string_literal: true

require_relative "tuple_columns"
module ControllerLiterals
  module_function

  def literal(n)
    case n
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    when Prism::SymbolNode then "::Symbol"
    when Prism::IntegerNode then "::Integer"
    when Prism::TrueNode, Prism::FalseNode then "bool"
    when Prism::NilNode then "nil"
    when Prism::IfNode, Prism::UnlessNode
      yes = n.statements&.body&.last
      tail = Prism::IfNode === n ? n.subsequent : n.else_clause
      no = Prism::ElseNode === tail ? tail.statements&.body&.last : tail
      lhs = literal(yes)
      rhs = no ? literal(no) : "nil"
      lhs == rhs ? lhs : nil
    end
  end

  def inventory(nodes,columns = {})
    return {} if nodes.grep(Prism::CallNode).any? { [:instance_variable_set,:remove_instance_variable].include?(_1.name) }
    writes = nodes.select { _1.class.name.start_with?("Prism::InstanceVariable") && !(Prism::InstanceVariableReadNode === _1) }
    writes.group_by(&:name).filter_map do |field,list|
      next unless list.all? { Prism::InstanceVariableWriteNode === _1 }
      types = list.map { columns.dig(_1,:type) || literal(_1.value) }.uniq - ["nil"]
      next unless types.size == 1 && types.first
      [field,[types.first,list.map { [_1.location.start_line,_1.location.start_offset,_1.value.type,columns[_1]] }]]
    end.to_h
  end

  def solve(rows,spaces,storage,positions)
    result = {}
    evidence = []
    rows.group_by { _1[:key].first }.each do |owner,local|
      name = owner.delete_prefix("::")
      next unless ControllerPage.controller?(name,spaces) && spaces[name]&.one?
      local = local.select { _1[:key][1] == :instance }
      nodes = local.map { _1[:node] }
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      columns = ENV["TUPLE_COLUMNS"] == "1" ? TupleColumns.derive(nodes) : {}
      columns.merge!(TupleColumns.helpers(local,rows,positions)) if ENV["COLUMN_HELPERS"] == "1"
      inventory(nodes,columns).each do |field,(type,writes)|
        next if spaces[name].first["defined_methods"].any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
        declared = storage[[owner,:instance,field]]
        if !declared.empty?
          next unless ENV["COLUMN_READ"] == "1" && declared.one? && writes.any? { _1.last }
          atoms = declared.first.split(" | ")
          next unless atoms.include?(type) && atoms.include?("nil") && (atoms - %w[::Integer ::Symbol ::String nil]).empty?
          local.each do |row|
            b = row[:node].body
            next unless row[:types] == ["untyped"] && Prism::StatementsNode === b && b.body.one?
            op = b.body.first
            next unless Prism::CallNode === op && op.safe_navigation? && !op.block && !op.arguments &&
              Prism::InstanceVariableReadNode === op.receiver && op.receiver.name == field
            contract = TupleColumns.contract(type,op.name)
            next unless contract
            result[[owner,:return,row[:key].last]] = "(#{contract.first})?"
            evidence << {owner:,field:,type:,writes:,declared:,contract:,site:row[:site],expr:op.slice,
              sources:local.map { _1.values_at(:path,:sha) }.uniq,
              requires:"all writers visible, no captured mutation, standard Array#each and RBS core dispatch; nil safe navigation"}
          end
          next
        end
        result[[owner,:ivar,field]] = "(#{type})?"
        evidence << {owner:,field:,type:,writes:,initial:"nil",sources:local.map { _1.values_at(:path,:sha) }.uniq,
          requires:"all writes visible including inherited actions, no dynamic writes, ordinary literal semantics and Array#each unpacking, no captured writes or binding mutation"}
        local.each do |row|
          b = row[:node].body
          next unless row[:types] == ["untyped"] && Prism::StatementsNode === b && b.body.one?
          next unless Prism::InstanceVariableReadNode === b.body.first && b.body.first.name == field
          result[[owner,:return,row[:key].last]] = "(#{type})?"
        end
      end
    end
    [result,evidence]
  end
end
