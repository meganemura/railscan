# frozen_string_literal: true

module RailsFacts
  module ScopeWitnesses
    # Infer an admissible parameter domain, never an exhaustive call contract.
    def witness(owner,scope,index,nodes,name)
      return if @job.inputs.disabled.include?('scope_witness')
      sites = @db.scope_calls.fetch([owner,scope],[])
      return if sites.empty?
      args = sites.map { |_,inputs| inputs[index] }
      if args.all? { Prism::CallNode === _1 && !_1.arguments && !_1.block && Prism::InstanceVariableReadNode === _1.receiver }
        readers = args.map(&:name).uniq
        return unless readers.one?
        fields = @job.signatures.select { |(_,key),_| key == readers.first.to_s }
        values = fields.values.uniq
        return unless values.one? && values.first == "::String?"
        return unless nodes.grep(Prism::CallNode).any? do |c|
          Prism::ConstantReadNode === c.receiver && c.arguments&.arguments&.one? && variable?(c.arguments.arguments.first,name)
        end
        return {name:,type:values.first,witnesses:sites.map(&:first),fields:fields.keys,
                assumes:"receiver uses one of the matching application readers and conversion accepts its input"}
      end
      return unless args.all? { Prism::LocalVariableReadNode === _1 }
      calls = nodes.grep(Prism::CallNode)
      accesses = calls.select { variable?(_1.receiver,name) }
      return unless accesses.any? && accesses.all? { _1.name == :[] && _1.arguments&.arguments&.one? && Prism::SymbolNode === _1.arguments.arguments.first }
      keys = accesses.map { _1.arguments.arguments.first.unescaped }.uniq
      return unless keys.size >= 2 && keys.all? { /\A[a-z_]\w*\z/.match?(_1) }
      producers = sites.zip(args).map do |(site,_),arg|
        statements = @db.tree(site[:path])
        fn = statements.grep(Prism::DefNode).find { _1.location.start_offset < site[:offset] && _1.location.end_offset > site[:offset] }
        return unless fn
        writes = @db.single_binding(statements,fn,arg.name)
        return unless writes.one? && Prism::LocalVariableWriteNode === writes.first && writes.first.location.end_offset <= site[:offset]
        value = writes.first.value
        return unless Prism::CallNode === value && !value.receiver
        value.name
      end
      samples = @db.record_literals.filter_map do |site,hash|
        pairs = hash.elements.grep(Prism::AssocNode).select { Prism::SymbolNode === _1.key }
        map = pairs.to_h { |pair| [pair.key.unescaped,pair.value] }
        next unless (keys - map.keys).empty?
        source = @db.tree(site[:path])
        constant = source.grep(Prism::ConstantWriteNode).find { _1.location.start_offset == site[:offset] }
        next unless constant
        next unless producers.all? do |producer|
          source.grep(Prism::DefNode).any? do |fn|
            fn.name == producer && source.grep(Prism::ConstantReadNode).any? do |ref|
              ref.name == constant.name && fn.location.start_offset < ref.location.start_offset &&
                ref.location.end_offset < fn.location.end_offset
            end
          end
        end
        types = keys.to_h do |key|
          type = case map[key]
                 when Prism::IntegerNode then "::Integer"
                 when Prism::StringNode then "::String"
                 end
          [key,type]
        end
        [site,types] if types.values.all?
      end
      return unless samples.map(&:last).uniq.one?
      fields = samples.first.last
      string_ops = calls.select { accesses.include?(_1.receiver) && %i[capitalize upcase downcase].include?(_1.name) }
      return unless string_ops.any? && string_ops.all? { fields[_1.receiver.arguments.arguments.first.unescaped] == "::String" }
      type = "{ " + fields.map { |key,t| "#{key}: #{t}" }.join(", ") + " }"
      {name:,type:,witnesses:sites.map(&:first),samples:,producers:,assumes:"admissible record shape only, not all actual arguments"}
    end
  end
end
