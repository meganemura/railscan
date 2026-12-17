# frozen_string_literal: true

require_relative "relation_flow"
module RailsFacts
  # nil denotes unknown query state. An empty key list denotes a scalar query.
  class Query
    include RelationFlow
    KEEP = %i[all order reorder where not joins includes preload eager_load left_joins left_outer_joins distinct references limit offset having none lock readonly extending excluding select from].freeze
    attr_reader :catalog, :edges, :scopes
    def initialize(catalog, edges, inputs)
      @inputs = inputs
      @catalog, @edges, @scopes = catalog, edges, {}
    end

    def resolve(node, owner, locals = {}, implicit = false)
      case node
      when Prism::StatementsNode
        env = locals.dup
        exits = []
        node.body[0...-1].each do |stmt|
          if (Prism::UnlessNode === stmt || Prism::IfNode === stmt) && stmt.statements&.body&.one? &&
              stmt.slice.match?(/ (?:unless|if) /) && !stmt.slice.start_with?("unless ","if ")
            action = stmt.statements.body.first
            if Prism::NextNode === action && action.arguments&.arguments&.one?
              exits << resolve(action.arguments.arguments.first,owner,env,implicit)
              next
            end
            next if Prism::CallNode === action && !action.receiver && action.name == :raise
          end
          return unless Prism::LocalVariableWriteNode === stmt
          env[stmt.name] = resolve(stmt.value,owner,env,implicit)
        end
        result = resolve(node.body.last,owner,env,implicit)
        result if result && exits.all? { _1 == result }
      when Prism::IfNode, Prism::UnlessNode
        a = resolve(node.statements,owner,locals,implicit)
        other = node.respond_to?(:subsequent) ? node.subsequent : node.else_clause
        b = resolve(other,owner,locals,implicit)
        a if a && a == b
      when Prism::CaseNode
        return unless node.else_clause
        all = node.conditions.map { resolve(_1.statements,owner,locals,implicit) }
        all << resolve(node.else_clause,owner,locals,implicit)
        all.first if all.uniq.one?
      when Prism::ElseNode then resolve(node.statements,owner,locals,implicit)
      when Prism::InstanceVariableReadNode then locals.fetch(node.name,@inputs.fields[[owner,node.name.to_s]])
      when Prism::LocalVariableReadNode then locals[node.name]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = node.slice.delete_prefix("::")
        [name, []] if catalog.models.key?(name)
      when Prism::CallNode
        return if node.block
        name = node.name.to_s
        if !node.receiver && !implicit
          return edges[[owner,name]] if !node.arguments
          return
        end
        receiver = node.receiver
        if node.name == :not && Prism::CallNode === receiver && receiver.name == :where && !receiver.arguments
          receiver = receiver.receiver
        end
        state = receiver ? resolve(receiver,owner,locals,implicit) : [owner, []]
        return unless state
        model, keys = state
        return edges[[model,name]] if !keys && !node.arguments
        return unless keys
        if %i[create! create build new].include?(node.name)
          args = node.arguments&.arguments || []
          return [model,nil] if args.empty? || (args.one? && (Prism::HashNode === args.first || Prism::KeywordHashNode === args.first))
          return
        end
        return if %i[where select].include?(node.name) && !node.arguments
        return if node.name == :not && !(Prism::CallNode === node.receiver && node.receiver.name == :where && !node.receiver.arguments)
        if %i[or merge and].include?(node.name)
          other = resolve(node.arguments&.arguments&.first,owner,locals,implicit)
          return state if other && keys == other.last && (node.name == :merge || other.first == model)
          return
        end
        return state if KEEP.include?(node.name)
        if %i[group regroup].include?(node.name)
          args = node.arguments&.arguments || []
          return if args.empty?
          fields = args.map do |arg|
            if Prism::SymbolNode === arg && arg.unescaped.match?(/\A\w+\z/)
              arg.unescaped
            elsif Prism::StringNode === arg && (match = /\A(\w+)\.(\w+)\z/.match(arg.unescaped))
              return unless catalog.models.dig(model,:table) == match[1] && catalog.tables.dig(match[1],match[2])
              match[2]
            else
              return
            end
          end
          return [model, ((node.name == :regroup ? [] : keys) + fields).uniq]
        end
        nested = scopes[[model,name]]
        [model, (keys + nested.last).uniq] if nested && nested.first == model
      end
    end

    def learn(definitions)
      loop do
        size = scopes.size
        definitions.each do |model,name,lambda|
          next if scopes.key?([model,name])
          result = resolve(lambda.body,model,{},true)
          scopes[[model,name]] = result if result && result.first == model
        end
        break if size == scopes.size
      end
    end

    def enter(node,owner,implicit)
      env = {}
      parents = catalog.contexts.fetch(node,[])
      parents.grep(Prism::CallNode).each do |call|
        next unless %i[find_each each].include?(call.name) && Prism::BlockNode === call.block
        params = call.block.parameters&.parameters&.requireds
        next unless params&.one? && Prism::RequiredParameterNode === params.first
        state = resolve(call.receiver,owner,env,implicit)
        env[params.first.name] = [state.first,nil] if state && state.last == []
      end
      parents.grep(Prism::StatementsNode).each do |body|
        body.body.take_while { _1.location.end_offset <= node.location.start_offset }.each do |stmt|
          if Prism::InstanceVariableWriteNode === stmt
            env[stmt.name] = resolve(stmt.value,owner,env,implicit)
          elsif Prism::CallNode === stmt && stmt.name == :each && Prism::BlockNode === stmt.block
            block = stmt.block.body
            next unless Prism::StatementsNode === block
            block.body.grep(Prism::InstanceVariableWriteNode).each do |write|
              state = resolve(write.value,owner,env,implicit)
              env[write.name] = nil unless state == env[write.name]
            end
          end
        end
      end
      env
    end

    def readers
      catalog.models.each do |owner,meta|
        meta[:body].grep(Prism::DefNode).each do |method|
          next if method.receiver || method.parameters || !(Prism::StatementsNode === method.body)
          body = method.body.body
          next unless body.size == 2 && Prism::UnlessNode === body.first
          first = body.first.statements&.body
          next unless first&.one? && Prism::ReturnNode === first.first && first.first.arguments&.arguments&.one?
          early = resolve(first.first.arguments.arguments.first,owner)
          normal = resolve(body.last,owner)
          edges[[owner,method.name.to_s]] = normal if early && early == normal
        end
      end
    end

    def aggregate(node, owner, columns, singleton = false, extension = nil)
      if node.name == :count && !node.block && !node.arguments && !@inputs.disabled.include?("outer_relation")
        flow = duplicated_count(node,owner)
        return flow if flow
      end
      if catalog.array_evidence[node] && !@inputs.disabled.include?("private_array_keyword")
        return catalog.array_evidence[node]
      end
      return if node.block
      implicit = singleton && catalog.models.key?(owner)
      if extension
        owner, inherited = edges[[owner,extension]]
        return unless owner && inherited == []
        implicit = true
      end
      env = enter(node,owner,implicit)
      if node.name == :count && !node.arguments && Prism::LocalVariableReadNode === node.receiver
        write = Array(catalog.locals[node]).find { _1.name == node.receiver.name }
        if write && Prism::ArrayNode === write.value && write.depth == node.receiver.depth
          return {type: "::Integer", rule: :array_count, assignment: write.slice,
                  assumes: "Array#count unchanged and no reflective writes"}
        end
      end
      if node.name == :count && !node.arguments && Prism::InstanceVariableReadNode === node.receiver
        guards = catalog.contexts.fetch(node,[]).grep(Prism::IfNode)
        guard = guards.find do |condition|
          predicate = condition.predicate
          Prism::CallNode === predicate && predicate.name == :is_a? && predicate.receiver&.slice == node.receiver.slice &&
            predicate.arguments&.slice == "Hash" && condition.statements&.body&.one? && condition.statements.location.start_offset <= node.location.start_offset &&
            condition.statements.location.end_offset >= node.location.end_offset
        end
        return {type: "::Integer", guard: guard.predicate.slice, rule: :hash_count} if guard
      end
      Array(catalog.locals[node]).each { |write| env[write.name] = resolve(write.value,owner,env,implicit) }
      model, keys = node.receiver ? resolve(node.receiver,owner,env,implicit) : (implicit ? [owner,[]] : nil)
      return unless model && keys
      args = node.arguments&.arguments || []
      return if args.size > 1
      field = catalog.literal(args.first)
      if node.name == :count
        value = "::Integer"
      elsif %i[minimum maximum].include?(node.name) && field
        type = columns[[model,field]] or return
        value = "#{type.delete_suffix('?')}?"
      elsif node.name == :sum && field && columns[[model,field]]
        proof = @inputs.records[[model,field]]
        return unless proof && proof[:rule] == :adapter
        value = keys.empty? ? "(#{proof[:product]} | 0)" : proof[:product]
      else
        return
      end
      if keys.any?
        types = keys.map { |k| columns[[model,k]] or return }
        key = types.one? ? types.first : "[#{types.join(', ')}]"
        value = "::Hash[#{key}, #{value}]"
      end
      {model:, keys:, field:, type: value, proof: @inputs.records[[model,field]]}
    end
  end
end
