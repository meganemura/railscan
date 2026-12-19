# frozen_string_literal: true
# Project the body of a single, unconditional yield of self through a
# particular block. No return claim for the method without a block.
require "prism"
module YieldEdge
  # Only a normal path through the prefix reaches the yield. No
  # unaccounted transfer, handler or second block may add a result.
  def sole_yield(fn,call)
    return unless Prism::StatementsNode === fn.body
    nullable = false
    actuals = call.arguments&.arguments || []
    params = fn.parameters
    if params || !actuals.empty? || !fn.body.body.one?
      return unless ENV["PREFIX_EDGE"] == "1"
      formals = params&.requireds || []
      return unless formals.all? { Prism::RequiredParameterNode === _1 } &&
        (params&.compact_child_nodes || []) == formals && actuals.size == formals.size
      return if actuals.any? { %i[splat_node keyword_hash_node forwarding_arguments_node].include?(_1.type) }
      prefix = fn.body.body[0...-1]
      if ENV["LITERAL_EDGE"] == "1" && ENV["NIL_EDGE"] == "1"
        guard = prefix.first
        if Prism::UnlessNode === guard && !guard.else_clause &&
           Prism::LocalVariableReadNode === guard.predicate && guard.statements&.body&.one?
          transfer = guard.statements.body.first
          index = formals.index { _1.name == guard.predicate.name }
          if index && Prism::StringNode === actuals[index] && Prism::ReturnNode === transfer &&
             transfer.arguments&.arguments&.one? && Prism::NilNode === transfer.arguments.arguments.first
            prefix.shift
            skipped = index
          end
        end
      end
      prefix.each do |node|
        if Prism::ReturnNode === node
          values = node.arguments&.arguments
          return unless ENV["NIL_EDGE"] == "1" && (!values || (values.one? && Prism::NilNode === values.first))
          nullable = true
        end
        return if %i[break_node next_node rescue_node rescue_modifier_node ensure_node
                     retry_node redo_node block_node yield_node lambda_node def_node super_node
                     forwarding_super_node].include?(node.type)
        prefix.concat(node.compact_child_nodes)
      end
    end
    last = fn.body.body.last
    [last,nullable,skipped] if Prism::YieldNode === last && last.arguments&.arguments&.one? && Prism::SelfNode === last.arguments.arguments.first
  end

  def results(paths=[])
    rows = super
    context = Thread.current[:yield_context] or return rows
    coverage,log,boot = context
    observed = calls(paths).group_by(&:path)
    delta = {}
    rows.group_by(&:path).each do |path,group|
      next unless path.end_with?(".rb") && observed.key?(path)
      source = File.binread(File.join(@root,path))
      next unless source.include?("yield")
      parsed = Prism.parse(source)
      next unless parsed.success?
      host = parsed.value.statements.body.first
      next unless Prism::ClassNode === host && Prism::ConstantReadNode === host.constant_path && host.body
      owner = "::#{host.constant_path.name}"
      definitions = host.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
      lookup = lambda do |name|
        defs = definitions[name]
        next unless defs&.one?
        fn = defs.first
        next unless !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
        matches = group.select { _1.owner == owner && !_1.singleton && !_1.built && _1.name == name.to_s && _1.line == fn.location.start_line && _1.returns.empty? }
        [fn.body.body.first,matches.first] if matches.one?
      end
      definitions.each_key do |name|
        call,row = lookup.call(name)
        next unless row && row.body == "untyped" && Prism::CallNode === call && !call.receiver
        block = call.block
        targets = definitions[call.name]
        next unless targets&.one?
        site,nullable,skipped = sole_yield(targets.first,call)
        next unless site
        edges = observed.fetch(path).select { _1.line == call.location.start_line && _1.name == call.name.to_s }
        next unless edges.one? && edges.first.kind == "typed" && edges.first.reached == ["#{owner}##{call.name}"]
        outer = coverage.check(owner,call.name,owner) or next
        if !block && ENV["ABSENT_EDGE"] == "1" && targets.first.body.body.one? && !call.arguments
          File.open(log + ".exceptions","a") do |f|
            f.puts JSON.generate(boot:,source:Digest::SHA256.hexdigest(source),path:,name:,line:row.line,outer:,
              yield_line:site.location.start_line,exception:"::LocalJumpError",normal:false,
              assumes:"Stable target and Ruby yield semantics. A bare send does not forward the caller block.")
          end
          next
        end
        next unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
        value = block.body.body.first
        inner = nil
        escape = Prism::BreakNode === value
        if escape
          next unless ENV["BREAK_EDGE"] == "1" && value.arguments&.arguments&.one?
          value = value.arguments.arguments.first
          next unless %i[false_node true_node string_node integer_node].include?(value.type)
        end
        type = case value
        when Prism::FalseNode then "false"
        when Prism::TrueNode then "true"
        when Prism::IntegerNode then "::Integer"
        when Prism::StringNode then "::String"
        when Prism::CallNode
          params = block.parameters
          next unless Prism::BlockParametersNode === params && params.locals.empty? && params.parameters&.compact_child_nodes&.one?
          arg = params.parameters.requireds.first
          next unless Prism::RequiredParameterNode === arg && Prism::LocalVariableReadNode === value.receiver && value.receiver.name == arg.name
          next if value.block || value.arguments || value.safe_navigation?
          node,result = lookup.call(value.name)
          next unless node && result.body.match?(/\A(?:::[A-Z]\w*)+\z/)
          inner = coverage.check(owner,value.name,owner) or next
          result.body
        else next
        end
        type = "(#{type} | nil)" if nullable
        delta[row] = type
        File.open(log,"a") do |f|
          f.puts JSON.generate(boot:,source:Digest::SHA256.hexdigest(source),path:,name:,line:row.line,outer:,inner:,type:,yield_line:site.location.start_line,nullable:,skipped:,escape:,
            assumes:"Complete boot lookup and same body, no mutation, direct block exit to the yielding call")
        end
      end
    end
    rows.map { |row| delta.key?(row) ? row.with(body:delta.fetch(row)) : row }
  end
end
