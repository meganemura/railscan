# frozen_string_literal: true

module IntegerJoin
  module_function

  # Definite Integer facts are intersected at a join. Only accept an
  # expression language without hidden assignments, blocks or returns.
  def solve(local,positions,updates,evidence)
    owner = local.first[:key].first
    groups = local.group_by { _1[:key].last }
    groups.each do |name,defs|
      next unless defs.one?
      row = defs.first
      body = row[:node].body
      next unless row[:types] == ["untyped"] && Prism::StatementsNode === body &&
        body.body.any? { Prism::IfNode === _1 }
      deps = []
      expr = lambda do |n,env|
        case n
        when Prism::IntegerNode then :int
        when Prism::LocalVariableReadNode then env[n.name]
        when Prism::ParenthesesNode
          expr.call(n.body.body.first,env) if Prism::StatementsNode === n.body && n.body.body.one?
        when Prism::OrNode, Prism::AndNode
          :bool if expr.call(n.left,env) == :bool && expr.call(n.right,env) == :bool
        when Prism::CallNode
          next unless CountRegion.ordinary?(n)
          if !n.receiver && !n.arguments
            targets = groups[n.name]
            next unless targets&.one? && !targets.first[:node].parameters &&
              ArrayReader.reached?(positions,row[:path],n,"#{owner}##{n.name}")
            key = [owner,:return,n.name]
            type = updates[key] || targets.first[:types]&.last
            deps << [key,type,n.location.start_offset,targets.first[:sha]]
            next :int if type == "::Integer"
            next :maybe if type == "(::Integer)?"
          elsif n.name == :to_i && !n.arguments
            :int if [:int,:maybe].include?(expr.call(n.receiver,env))
          elsif n.arguments&.arguments&.one?
            next unless expr.call(n.receiver,env) == :int && expr.call(n.arguments.arguments.first,env) == :int
            next :int if [:+,:-,:*,:/].include?(n.name)
            :bool if [:==,:>,:<,:>=,:<=].include?(n.name)
          end
        end
      end
      step = lambda do |list,env|
        list.each do |stmt|
          case stmt
          when Prism::LocalVariableWriteNode
            value = expr.call(stmt.value,env)
            return unless value
            env[stmt.name] = value
          when Prism::IfNode
            return unless expr.call(stmt.predicate,env) == :bool && stmt.statements
            alt = stmt.subsequent
            return if alt && !(Prism::ElseNode === alt)
            a = step.call(stmt.statements.body,env.dup)
            b = step.call(alt&.statements&.body || [],env.dup)
            return unless a && b
            env = a.select { |k,v| b[k] == v }
          else return
          end
        end
        env
      end
      env = step.call(body.body[0...-1],{})
      next unless env && expr.call(body.body.last,env) == :int && deps.any?
      updates[[owner,:return,name]] = "::Integer"
      evidence << {site:row.values_at(:path,:sha,:site),deps:,join:env,
        requires:"standard Integer operations and NilClass#to_i, zero division raises; normal completion only"}
    end
  end
end
