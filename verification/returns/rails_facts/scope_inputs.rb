# frozen_string_literal: true

module RailsFacts
  # A witnessed input domain, not an assertion that other objects cannot work.
  class ScopeInputs
    def initialize(job)
      @job = job
      @db = job.db
    end

    def variable?(node, name)
      Prism::LocalVariableReadNode === node && node.name == name
    end

    attr_reader :domains
    def learn(scopes)
      @domains = {}
      loop do
        size = domains.size
        scopes.each do |owner,name,lambda,_|
          next unless @job.query.scopes.key?([owner,name]) && Prism::LambdaNode === lambda
          next if domains.key?([owner,name])
          domain = resolve(owner,lambda)
          domains[[owner,name]] = domain if domain
        end
        break if domains.size == size
      end
    end

    def receiver(call,owner)
      return owner unless call.receiver
      @job.query.resolve(call.receiver,owner,{},true)&.first
    end

    def constraints(owner,nodes,name)
      values = []
      nodes.grep(Prism::CallNode).each do |call|
        args = call.arguments&.arguments || []
        next if args.empty?
        model = receiver(call,owner)
        next unless model
        inputs = domains[[model,call.name.to_s]]
        args.each_with_index do |arg,i|
          next unless inputs && inputs[i]
          simple = variable?(arg,name)
          fallback = Prism::OrNode === arg && variable?(arg.left,name) && Prism::ArrayNode === arg.right && arg.right.elements.empty?
          next unless simple || fallback
          type = inputs[i][:type]
          next if fallback && !type.start_with?("::Array[")
          values << [type, [model,call.name,i]]
        end
        next unless call.name == :where
        if args.size == 2 && Prism::StringNode === args.first && variable?(args.last,name)
          sql = args.first.unescaped
          values << ["::String",sql] if /\A\w+\s+MATCH\s+\?\z/i.match?(sql)
          if (m = /\A(\w+)\s*(?:>=?|<=?|=)\s*\?\z/.match(sql))
            type = @job.columns[[model,m[1]]]
            values << [type.delete_suffix("?"), sql] if type
          end
        end
        args.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode).each do |pair|
          key = @db.literal(pair.key)
          if Prism::HashNode === pair.value && key
            related = @job.signatures[[model,key]]&.delete_suffix("?")&.delete_prefix("::")
            pair.value.elements.grep(Prism::AssocNode).each do |inner|
              next unless variable?(inner.value,name)
              nested_key = @db.literal(inner.key)
              target = @job.signatures[[related,nested_key.delete_suffix("_id")]] if nested_key
              next unless target && @db.models.key?(target.delete_suffix("?").delete_prefix("::"))
              values << ["::Array[#{target.delete_suffix('?')}]",[related,nested_key,:membership]] if name.to_s.pluralize == name.to_s
            end
          end
          next unless variable?(pair.value,name)
          next unless key
          attr = @job.columns[[model,key]]
          if attr && nodes.any? { Prism::CallNode === _1 && _1.name == :empty? && variable?(_1.receiver,name) }
            values << ["::Array[#{attr.delete_suffix('?')}]",[model,key,:membership]]
          elsif (target = @job.signatures[[model,key.delete_suffix("_id")]])
            klass = target.delete_suffix("?").delete_prefix("::")
            if @db.models.key?(klass)
              plural = name.to_s.pluralize == name.to_s && name.to_s != key
              values << [plural ? "::Array[::#{klass}]" : "::#{klass}",[model,key,plural ? :membership : :model]]
            end
          end
        end
      end
      values
    end

    def resolve(owner, lambda)
      params = lambda.parameters&.parameters
      return [] unless params
      list = params.requireds + params.optionals
      return unless params.compact_child_nodes == list && list.all? { _1.respond_to?(:name) }
      nodes = [lambda.body]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return if nodes.any? { Prism::BlockNode === _1 }
      list.map do |param|
        name = param.name
        return if nodes.any? { Prism::LocalVariableWriteNode === _1 && _1.name == name }
        constraints = constraints(owner,nodes,name)
        types = constraints.map(&:first).map { _1.delete_suffix("?") }.uniq
        return if types.size > 1
        arg = if types.one?
                {name:,type: types.first,witnesses: constraints}
              else
                by_operations(nodes,name)
              end
        return unless arg
        nullable = nodes.any? do |n|
          (Prism::CallNode === n && (n.safe_navigation? || %i[nil? ! try].include?(n.name)) && variable?(n.receiver,name)) ||
            (Prism::IfNode === n && variable?(n.predicate,name)) ||
            (Prism::AndNode === n && variable?(n.left,name))
        end
        nullable ||= constraints.any? && constraints.all? { |t,_| t.end_with?("?") }
        if Prism::OptionalParameterNode === param
          arg[:optional] = true
          nullable ||= Prism::NilNode === param.value
          return unless nullable || (Prism::ArrayNode === param.value && arg[:type].start_with?("::Array[")) ||
            (Prism::IntegerNode === param.value && arg[:type] == "::Integer")
        end
        arg[:type] += "?" if nullable && !arg[:type].end_with?("?")
        arg
      end
    end

    def by_operations(nodes,name)
      witnesses = []
      nullable = false
      methods = []
      nodes.grep(Prism::CallNode).each do |call|
        if variable?(call.receiver,name)
          if %i[nil? ! present? blank?].include?(call.name)
            nullable = true
          elsif call.name == :try
            nullable = true
            target = @db.literal(call.arguments&.arguments&.first)
            return unless target
            methods << target
          elsif !call.arguments
            methods << call.name.to_s
          else
            return
          end
        end
      end
      if methods.any?
        candidates = @db.models.select do |model, meta|
          methods.all? do |method|
            @job.signatures.key?([model,method]) || meta[:body].grep(Prism::DefNode).any? { !_1.receiver && _1.name.to_s == method } ||
              (method.end_with?("?") && @job.columns[[model,method.chop]]&.delete_suffix("?") == "bool")
          end
        end.keys
        # Require independent evidence of an operation; names alone do not suffice.
        candidates &= [name.to_s.camelize] if candidates.size > 1
        return unless candidates.one?
        witnesses << [candidates.first,methods.uniq]
      end
      domains = witnesses.map(&:first).uniq
      return unless domains.one?
      {name:, type: "::#{domains.first}#{nullable ? '?' : ''}", witnesses:}
    end
  end
end
