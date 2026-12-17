# frozen_string_literal: true

module RailsFacts
  # nil denotes unknown query state. An empty key list denotes a scalar query.
  class Query
    KEEP = %i[all order reorder where not joins includes preload eager_load left_joins left_outer_joins distinct references limit offset having none lock readonly extending excluding select].freeze
    attr_reader :catalog, :edges, :scopes
    def initialize(catalog, edges)
      @catalog, @edges, @scopes = catalog, edges, {}
    end

    def resolve(node, owner, locals = {}, implicit = false)
      case node
      when Prism::StatementsNode
        env = locals.dup
        node.body[0...-1].each do |stmt|
          return unless Prism::LocalVariableWriteNode === stmt
          env[stmt.name] = resolve(stmt.value,owner,env,implicit)
        end
        resolve(node.body.last,owner,env,implicit)
      when Prism::IfNode, Prism::UnlessNode
        a = resolve(node.statements,owner,locals,implicit)
        other = node.respond_to?(:subsequent) ? node.subsequent : node.else_clause
        b = resolve(other,owner,locals,implicit)
        a if a && a == b
      when Prism::ElseNode then resolve(node.statements,owner,locals,implicit)
      when Prism::LocalVariableReadNode then locals[node.name]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        name = node.slice.delete_prefix("::")
        [name, []] if catalog.models.key?(name)
      when Prism::CallNode
        return if node.block
        name = node.name.to_s
        if !node.receiver && !implicit
          return edges[[owner,name]] if !node.arguments && edges[[owner,name]]&.last
          return
        end
        state = node.receiver ? resolve(node.receiver,owner,locals,implicit) : [owner, []]
        return unless state
        model, keys = state
        return if node.name == :select && !node.arguments
        if %i[or merge and].include?(node.name)
          other = resolve(node.arguments&.arguments&.first,owner,locals,implicit)
          return state if other && keys == other.last && (node.name == :merge || other.first == model)
          return
        end
        return state if KEEP.include?(node.name)
        if %i[group regroup].include?(node.name)
          args = node.arguments&.arguments || []
          return unless args.any? && args.all? { Prism::SymbolNode === _1 && _1.unescaped.match?(/\A\w+\z/) }
          return [model, ((node.name == :regroup ? [] : keys) + args.map(&:unescaped)).uniq]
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

    def aggregate(node, owner, columns, singleton = false)
      return if node.block
      model, keys = node.receiver ? resolve(node.receiver,owner) : (singleton && catalog.models.key?(owner) ? [owner,[]] : nil)
      return unless model
      args = node.arguments&.arguments || []
      return if args.size > 1
      field = catalog.literal(args.first)
      if node.name == :count
        value = "::Integer"
      elsif %i[minimum maximum].include?(node.name) && field
        type = columns[[model,field]] or return
        value = "#{type}?"
      else
        return
      end
      if keys.any?
        types = keys.map { |k| columns[[model,k]] or return }
        key = types.one? ? types.first : "[#{types.join(', ')}]"
        value = "::Hash[#{key}, #{value}]"
      end
      {model:, keys:, type: value}
    end
  end
end
