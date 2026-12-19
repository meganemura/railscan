# frozen_string_literal: true
require "prism"
require "rbs"
require "digest"

# Preserve implicit nil and non-string fallbacks at a caller. A contract
# describes ALL normal results of one expression, never a sample value.
module NormalInputs
  module_function

  def exits(node, sites, guards = [])
    case node
    when Prism::IfNode, Prism::UnlessNode
      return unless node.statements&.body&.one?
      guard = node.predicate.location.start_offset
      yes = exits(node.statements.body.first,sites,guards+[[guard,:then]]) or return
      other = Prism::UnlessNode === node ? node.else_clause : node.subsequent
      path = guards+[[guard,:else]]
      if other.nil?
        no = [{types:["nil"],guards:path,implicit:node.location.start_offset}]
      else
        if Prism::ElseNode === other
          return unless other.statements&.body&.one?
          other = other.statements.body.first
        end
        no = exits(other,sites,path) or return
      end
      yes+no
    when Prism::CallNode
      key = [node.location.start_offset,node.location.end_offset,node.name]
      proof = sites[key] or return
      return unless proof[:complete] && proof[:dependencies]&.any? && proof[:types]&.any?
      return if proof[:types].any? { |t| t.match?(/\b(untyped|void|bot)\b/) }
      [proof.merge(site:key,guards:)]
    when Prism::SymbolNode, Prism::IntegerNode, Prism::StringNode
      type = {symbol_node:"::Symbol",integer_node:"::Integer",string_node:"::String"}.fetch(node.type)
      [{types:[type],guards:,literal:node.location.start_offset}]
    when Prism::NilNode
      [{types:["nil"],guards:,literal:node.location.start_offset}]
    end
  end

  # Adjacent statements only. All intervening wrappers must be direct
  # positional applications without other expressions, blocks or splats.
  def derive(fn,sites)
    return unless Prism::StatementsNode === fn.body
    write, next_stmt = fn.body.body
    return unless Prism::LocalVariableWriteNode === write && write.depth.zero?
    rows = exits(write.value,sites) or return
    call = Prism::InstanceVariableWriteNode === next_stmt ? next_stmt.value : next_stmt
    path = []
    while Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      path << [call.name,call.location.start_offset]
      call = call.arguments.arguments.first
    end
    return unless path.any? && Prism::LocalVariableReadNode === call && call.depth.zero? && call.name == write.name
    types = rows.flat_map { _1.fetch(:types) }.uniq
    signature = types.join(" | ")
    RBS::Parser.parse_type(signature,require_eof:true)
    {digest:Digest::SHA256.hexdigest(fn.slice),argument:signature,rows:,calls:path.reverse,
     verified:false,requires:"all normal exits covered, direct dispatch, no external local mutation"}
  rescue RBS::ParsingError
    nil
  end
  # Total tables indexed by *input alternative*. An exceptional-only
  # result needs its own evidence. Never narrow the original input.
  def propagate(input,tables)
    types = input[:rows].flat_map { _1[:types] }.uniq
    steps = []
    input[:calls].each do |site|
      table = tables[site] or break
      break unless types.all? do |t|
        rule = table[t]
        rule && rule[:complete] && rule[:dependencies]&.any? &&
          (rule[:raises_only] ? rule[:outputs] == [] : rule[:outputs]&.any?) &&
          rule[:outputs].none? { _1.match?(/\b(untyped|void|bot)\b/) }
      end
      rules = table.slice(*types)
      outputs = rules.values.flat_map { _1[:outputs] }.uniq
      result = outputs.empty? ? nil : outputs.join(" | ")
      RBS::Parser.parse_type(result,require_eof:true) if result
      steps << {site:,inputs:types,rules:,result:}
      types = outputs
      break if types.empty?
    end
    input.merge(steps:,normal:steps.size == input[:calls].size ? steps.last[:result] : nil)
  rescue RBS::ParsingError
    input.merge(steps:[],normal:nil)
  end

end
