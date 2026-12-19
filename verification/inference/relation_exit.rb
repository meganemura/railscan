# frozen_string_literal: true
module RelationExit
  module_function

  def transfer(expr,row,positions,updates,index=nil)
    expr = expr.value if Prism::InstanceVariableWriteNode === expr
    return unless CountRegion.ordinary?(expr) && expr.name == :none && !expr.arguments
    recv = expr.receiver
    return unless CountRegion.ordinary?(recv) && !recv.receiver && !recv.arguments
    owner = row[:key].first
    type = updates[[owner,:return,recv.name]]
    return unless type && ArrayReader.reached?(positions,row[:path],recv,"#{owner}##{recv.name}")
    members = type.split(" | ").map { /\Asingleton\((::\w+)\)\z/.match(_1)&.[](1) }
    return unless members.all? && members.size > 1
    names = members.map { "#{_1}.none" }.sort
    expected = members.map { "#{_1}::ActiveRecord_Relation" }.sort
    loc = expr.location
    hits = positions.select do |(file,start,finish,method),*|
      file == row[:path] && method == "none" &&
        start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
        finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
    end
    return unless hits.one?
    _,status,decl,result = hits.first
    # Propose for the first iteration only. No speculation can count as
    # a fixed point: the receiver update forces a second, exact check.
    if index && status == "untyped" && decl.nil?
      contracts = members.map do |model|
        entries = index.fetch([model,:singleton,:none],[])
        return unless entries.one?
        path,member = entries.first
        signature = member.location.source
        return unless signature == "def self.none: () -> #{model}::ActiveRecord_Relation"
        [path,signature]
      end
      return {receiver:recv.name,provisional:true,contracts:,hit:hits.first,values:expected}
    end
    return unless status == "typed" && decl&.sort == names &&
      result&.delete_prefix("(")&.delete_suffix(")")&.split(" | ")&.sort == expected
    {receiver:recv.name,source:row.values_at(:path,:sha,:site),hit:hits.first,values:expected}
  end

  def solve(rows,positions,updates,proof,index=nil)
    rows.each do |row|
      owner,kind,name = row[:key]
      body = row[:node].body
      next unless kind == :instance && row[:types] == ["untyped"] && Prism::StatementsNode === body
      key = [owner,:return,name]
      next if updates.key?(key)
      values = [body.body.last]
      valid = body.body[0...-1].all? do |stmt|
        if Prism::InstanceVariableWriteNode === stmt && Prism::IntegerNode === stmt.value
          true
        elsif Prism::IfNode === stmt && !stmt.subsequent && Prism::InstanceVariableReadNode === stmt.predicate &&
            stmt.statements&.body&.one? && Prism::ReturnNode === (ret = stmt.statements.body.first) &&
            ret.arguments&.arguments&.one?
          values << ret.arguments.arguments.first
        end
      end
      next unless valid
      exits = values.map { transfer(_1,row,positions,updates,index) }
      next unless exits.all?
      updates[key] = exits.flat_map { _1[:values] }.uniq.sort.join(" | ")
      proof << {key:,exits:,requires:"exact dispatch for every grounded class and normal exit; ordinary AR none"}
    end
  end
end
