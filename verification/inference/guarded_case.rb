# frozen_string_literal: true
# Exact Symbol cases. Explicit checked raise has no normal exit.
# Missing else has a normal nil exit. Never narrow the public parameter.
module GuardedCase
  def allow_implicit_nil? = ENV["CASE_NIL"] == "1"

  def guarded_case(expr,row,args,info)
    return unless Prism::CaseNode === expr && Prism::LocalVariableReadNode === expr.predicate
    index = row[:params].index(expr.predicate.name.to_s)
    fallback = expr.else_clause&.statements&.body
    return unless index
    implicit = !expr.else_clause && allow_implicit_nil?
    unless implicit
      return unless fallback&.one?
      call = fallback.first
      return unless Prism::CallNode === call && call.slice == "Kernel.raise ArgumentError"
      loc = call.location
      site = [row[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
              {"line"=>loc.end_line,"column"=>loc.end_character_column},"raise"]
      return unless @indices.all? do |idx|
        hits = idx[site]
        hits&.one? && hits.first.drop(1) == ["typed",["::Kernel#raise"]]
      end
    end
    return unless expr.conditions.all? do |arm|
      arm.statements&.body&.one? && arm.conditions.all? { Prism::SymbolNode === _1 }
    end
    if implicit
      info[:seeds] << {value:"nil",proof:{implicit_nil:true,line:expr.location.start_line}}
    end
    default = implicit ? "unmatched case returns nil" : "Kernel.raise has no normal exit"
    info[:guard] = {site:,index:,axioms:["Symbol#=== identity",default],
                    keys:expr.conditions.flat_map { _1.conditions.map(&:unescaped) }}
    expr.conditions.each do |arm|
      arm.conditions.each do |literal|
        narrowed = args.dup
        narrowed[index] = literal
        walk(arm.statements.body.first,row,narrowed,info)
      end
    end
    true
  end
end

# Preserve the exact alternatives in graph.json. A read-only RBS view of
# fresh pluck rows can forget correlation across rows, but never combine
# several independently varying fields. Only new guarded roots qualify.
def guarded_row_view(nodes,id,types)
  return if types.one?
  todo = [id]
  seen = {}
  guarded = false
  until todo.empty?
    key = todo.pop
    next if seen[key]
    seen[key] = true
    node = nodes.fetch(key)
    return if node[:open] || node[:seeds].any? { !_1[:proof][:columns] }
    guarded ||= node[:guard]
    todo.concat(node[:deps])
  end
  return unless guarded
  rows = types.map do |type|
    arr = RBS::Parser.parse_type(type)
    return unless RBS::Types::ClassInstance === arr && arr.name.to_s == "::Array" && arr.args.one?
    tuple = arr.args.first
    return unless RBS::Types::Tuple === tuple
    tuple.types.map(&:to_s)
  end
  return unless rows.map(&:size).uniq.one?
  fields = rows.transpose.map(&:uniq)
  return unless fields.count { _1.size > 1 } == 1
  "::Array[[#{fields.map { _1.join(' | ') }.join(', ')}]]"
end
