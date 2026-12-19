# frozen_string_literal: true
module GroupRead
  module_function

  def solve(rows,positions,state,storage)
    out = {}
    proof = []
    return [out,proof] unless storage && storage[:group] == :group_storage && storage[:conflicts].empty?
    rows.each do |row|
      owner,kind,id = row[:key]
      next unless kind == :instance && id != :initialize && row[:types]&.last == "untyped"
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body.size == 2
      guard,read = body.body
      next unless Prism::UnlessNode === guard && !guard.else_clause && guard.statements&.body&.one?
      test = guard.predicate
      next unless Prism::InstanceVariableReadNode === test
      early = guard.statements.body.first
      next unless Prism::ReturnNode === early && early.arguments&.arguments&.one?
      value = early.arguments.arguments.first
      next unless Prism::NilNode === value || Prism::IntegerNode === value
      next unless CountRegion.ordinary?(read) && read.name == :[] && read.arguments&.arguments&.one?
      next unless Prism::InstanceVariableReadNode === read.receiver && read.receiver.name == test.name
      next unless Prism::LocalVariableReadNode === read.arguments.arguments.first
      field = [owner,:ivar,test.name]
      sources = storage[:origins].select { _1[:field] == field }
      next unless sources.one? && state[field] && state[field] == storage[:claims].to_h[field]
      loc = read.location
      hits = positions.select do |(path,start,finish,method),*|
        path == row[:path] && method == "[]" &&
          start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
          finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
      end
      next unless hits.one? && (%w[untyped no_method].include?(hits.first[1]) && hits.first[2].nil? || hits.first[1..2] == ["typed",["::Hash#[]"]])
      key = [owner,:return,id]
      out[key] = Prism::NilNode === value ? "::Integer?" : "::Integer"
      proof << {key:,field:,source:row.values_at(:key,:sha,:path,:site),guard:guard.slice,site:hits.first,
        storage:sources.first,requires:"same field, stable standard Hash and default zero across guard and read, no mutation through aliases or key effects; revoke on writer, dispatch, default or control change"}
    end
    [out,proof]
  end
end
