# frozen_string_literal: true

require_relative "scope_witnesses"
module RailsFacts
  # A witnessed input domain, not an assertion that other objects cannot work.
  class ScopeInputs
    include ScopeWitnesses
    def initialize(job)
      @job = job
      @db = job.db
    end

    def variable?(node, name)
      node = node.value if Prism::ImplicitNode === node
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
          domain = resolve(owner,lambda,name)
          domains[[owner,name]] = domain if domain
        end
        break if domains.size == size
      end
    end

    def receiver(call,owner)
      return owner unless call.receiver
      return receiver(call.receiver,owner) if call.name == :not && Prism::CallNode === call.receiver && call.receiver.name == :where
      @job.query.resolve(call.receiver,owner,{},true)&.first
    end

    def constraints(owner,nodes,name)
      values = []
      nodes.grep(Prism::CallNode).each do |call|
        args = call.arguments&.arguments || []
        next if args.empty?
        model = receiver(call,owner)
        if !model && Prism::LocalVariableReadNode === call.receiver
          writes = nodes.grep(Prism::LocalVariableWriteNode).select { _1.name == call.receiver.name }
          if writes.one? && writes.first.location.end_offset <= call.location.start_offset
            state = @job.query.resolve(writes.first.value,owner,{},true)
            model = state.first if state && state.last
          end
        end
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
        next unless %i[where not].include?(call.name)
        if Prism::StringNode === args.first && args.size > 2
          binds = args.first.unescaped.strip.split(/\s+OR\s+/i)
          if binds.size == args.size-1 && args.drop(1).all? { variable?(_1,name) }
            targets = binds.map do |bind|
              match = /\A(\w+)\.(\w+)_id\s*=\s*\?\z/.match(bind)
              next unless match
              models = @db.models.select { |_,m| m[:table] == match[1] }.keys
              @job.signatures[[models.first,match[2]]]&.delete_suffix("?") if models.one?
            end
            values << [targets.first,binds] if targets.uniq.one? && targets.first
          end
        end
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
            related = @job.edges[[model,key]]&.first
            tables = @db.models.select { |_,m| m[:table] == key }.keys
            related ||= tables.first if tables.one?
            pair.value.elements.grep(Prism::AssocNode).each do |inner|
              next unless variable?(inner.value,name)
              nested_key = @db.literal(inner.key)
              next unless nested_key
              target = @job.signatures[[related,nested_key.delete_suffix("_id")]]
              next unless target && @db.models.key?(target.delete_suffix("?").delete_prefix("::"))
              base = target.delete_suffix("?")
              type = if name.to_s.pluralize == name.to_s
                       "(::Array[#{base}] | #{base}::ActiveRecord_Relation)"
                     else
                       base
                     end
              values << [type,[related,nested_key,:membership]]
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
              fk = @job.columns[[model,"#{key}_id"]]
              relationship = @db.models[model][:macros].find { |_,c,k,_| c.name == :belongs_to && k == key }
              by_id = @db.models[model][:macros].find do |_,c,k,opts|
                c.name == :belongs_to && k == key.delete_suffix("_id") &&
                  (opts.keys & %w[foreign_key primary_key polymorphic]).empty?
              end
              if plural && by_id && key.end_with?("_id") && attr &&
                  !@job.inputs.disabled.include?("relation_membership") &&
                  @job.boot.dig(model,"associations",key.delete_suffix("_id")) == klass &&
                  @job.boot.dig(klass,"primary_key") == "id" &&
                  @job.columns[[klass,"id"]]&.delete_suffix("?") == attr.delete_suffix("?")
                base = "::#{klass}"
                values << ["(::Array[#{base}] | ::Array[#{attr.delete_suffix('?')}] | #{base}::ActiveRecord_Relation)",
                           [model,key,:relation_membership,klass,"id",attr,by_id.first]]
              elsif plural && fk && relationship && (relationship.last.keys & %w[foreign_key primary_key polymorphic]).empty?
                values << ["(::Array[::#{klass}] | ::Array[#{fk.delete_suffix('?')}])",
                           [model,key,:membership_or_ids,relationship.first,fk]]
              else
                values << [plural ? "::Array[::#{klass}]" : "::#{klass}",[model,key,plural ? :membership : :model]]
              end
            end
          end
        end
      end
      values
    end

    def resolve(owner, lambda, scope)
      params = lambda.parameters&.parameters
      return [] unless params
      list = params.requireds + params.optionals
      return unless params.compact_child_nodes == list && list.all? { _1.respond_to?(:name) }
      nodes = [lambda.body]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return if nodes.any? { Prism::BlockNode === _1 }
      list.each_with_index.map do |param,index|
        name = param.name
        return if nodes.any? { Prism::LocalVariableWriteNode === _1 && _1.name == name }
        constraints = constraints(owner,nodes,name)
        types = constraints.map(&:first).map { _1.delete_suffix("?") }.uniq
        return if types.size > 1
        arg = if types.one?
                {name:,type: types.first,witnesses: constraints}
              else
                by_operations(nodes,name) || witness(owner,scope,index,nodes,name)
              end
        return unless arg
        nullable = nodes.any? do |n|
          (Prism::CallNode === n && (n.safe_navigation? || %i[nil? ! try].include?(n.name)) && variable?(n.receiver,name)) ||
            (Prism::IfNode === n && variable?(n.predicate,name)) ||
            (Prism::AndNode === n && variable?(n.left,name))
        end
        nullable ||= nodes.any? { Prism::UnlessNode === _1 && variable?(_1.predicate,name) }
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
