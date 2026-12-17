# frozen_string_literal: true

require_relative "numeric_fields"
module OptionDomain
  module_function
  def lookup(expr)
    return unless Prism::CallNode === expr && expr.name == :[] && !expr.block && !expr.safe_navigation? &&
      Prism::LocalVariableReadNode === expr.receiver && expr.arguments&.arguments&.one?
    key = expr.arguments.arguments.first
    [expr.receiver.name,key.unescaped] if Prism::SymbolNode === key
  end

  def match(write)
    branch = write.value
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent &&
      branch.statements&.body&.one? && branch.subsequent.statements&.body&.one?
    guard = branch.predicate
    return unless Prism::CallNode === guard && guard.name == :include? && !guard.block &&
      Prism::ArrayNode === guard.receiver && guard.arguments&.arguments&.one?
    choices = guard.receiver.elements
    return unless choices.any? && choices.all? { Prism::StringNode === _1 }
    input = lookup(guard.arguments.arguments.first)
    yes = branch.statements.body.first
    no = branch.subsequent.statements.body.first
    return unless input && Prism::CallNode === yes && yes.name == :to_sym && !yes.block && !yes.arguments &&
      lookup(yes.receiver) == input && Prism::SymbolNode === no
    values = (choices.map(&:unescaped)+[no.unescaped]).uniq.sort
    return unless values.all? { _1.match?(/\A[a-zA-Z_]\w*\z/) }
    {input:,values:,write:write.slice,line:write.location.start_line,field:write.name}
  end

  def solve(root,rows,spaces,storage,index,positions,bodies)
    fields = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name == :initialize && row[:member]
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && ns.first["prepends"] == []
      body = row[:node].body
      next unless Prism::StatementsNode === body
      body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
        origin = match(write)
        next unless origin && storage[[owner,:instance,write.name]].empty?
        next unless row[:node].parameters&.requireds&.any? { Prism::RequiredParameterNode === _1 && _1.name == origin[:input].first }
        next if ns.first["defined_methods"].any? { _1["name"] == "#{write.name.to_s.delete_prefix('@')}=" }
        local = rows.select { _1[:key].take(2) == [owner,:instance] }
        nodes = local.map { _1[:node] }
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        next unless nodes.select { |n| n.respond_to?(:name) && n.name == write.name && !(Prism::InstanceVariableReadNode === n) } == [write]
        t = "(#{origin[:values].map { |v| ":#{v}" }.join(' | ')})?"
        next unless RBS::Parser.parse_type(t)
        fields[[owner,:ivar,write.name]] = t
        proof << origin.merge(owner:,type:t,path:row[:path],sha:row[:sha],initial:"nil",
          requires:"stable identical Hash/Parameters lookup, ordinary string equality and to_sym, no hidden writes")
      end
    end
    if ENV["NUMERIC_FIELDS"] == "1"
      numbers,sites = NumericFields.solve(rows,spaces,storage)
      fields.merge!(numbers)
      proof.concat(sites)
    end
    readers,evidence = NullableReader.solve(root,rows,spaces,index,fields,positions,bodies)
    rows.each do |row|
      owner,kind,name = row[:key]
      body = row[:node].body
      next unless kind == :instance && row[:types] == ["untyped"] && Prism::StatementsNode === body && body.body.one?
      expr = body.body.first
      t = if ENV["OPTION_EQUALITY"] == "1" && Prism::CallNode === expr && expr.name == :== &&
              !expr.safe_navigation? && !expr.block && expr.arguments&.arguments&.one? && Prism::SymbolNode === expr.arguments.arguments.first &&
              Prism::CallNode === expr.receiver && !expr.receiver.receiver && !expr.receiver.arguments && !expr.receiver.block &&
              readers.key?([owner,:reader,expr.receiver.name]) &&
              ArrayReader.reached?(positions,row[:path],expr.receiver,"#{owner}##{expr.receiver.name}")
            proof << {owner:,name:,sha:row[:sha],site:row[:site],requires:"standard Symbol and nil equality against symbol literal"}
            "bool"
          elsif Prism::InstanceVariableReadNode === expr
            fields[[owner,:ivar,expr.name]]
          elsif Prism::CallNode === expr && !expr.receiver && !expr.arguments && !expr.block &&
              ArrayReader.reached?(positions,row[:path],expr,"#{owner}##{expr.name}")
            readers[[owner,:reader,expr.name]]
          end
      fields[[owner,:return,name]] = t if t
    end
    if ENV["NUMERIC_NORMAL"] == "1" && numbers
      normal,rules = NumericFields.normal(rows,positions,numbers,evidence)
      fields.merge!(normal)
      proof.concat(rules)
    end
    [fields.merge(readers),proof+evidence]
  end
end
