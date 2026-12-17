# frozen_string_literal: true

# Count the inputs in the saved signatures. This does not tell us which
# calls the parameter inference in the gem saw.
require "rbs"
require "prism"

module OwnResults
  module SavedParameters
    module_function

    # Positional names need not agree. Keyword names are part of the call.
    def slots(params)
      return [] unless params

      keys = params.requireds.each_index.map { [:required, _1] }
      keys.concat(params.optionals.each_index.map { [:optional, _1] })
      keys << :rest if params.rest.is_a?(Prism::RestParameterNode)
      keys.concat(params.posts.each_index.map { [:post, _1] })
      params.keywords.each do |kw|
        keys << [kw.is_a?(Prism::RequiredKeywordParameterNode) ? :keyword : :optional_keyword, kw.name]
      end
      case params.keyword_rest
      when Prism::KeywordRestParameterNode then keys << :keyword_rest
      when Prism::ForwardingParameterNode then keys << :forward
      end
      keys << :block if params.block
      keys
    end

    def names(params)
      return {} unless params

      nodes = params.requireds + params.optionals
      nodes << params.rest if params.rest.is_a?(Prism::RestParameterNode)
      nodes.concat(params.posts).concat(params.keywords)
      nodes << params.keyword_rest if params.keyword_rest
      nodes << params.block if params.block
      slots(params).zip(nodes.map { _1.name.to_s if _1.respond_to?(:name) && _1.name }).to_h
    end

    def collect(declarations, parent, index)
      declarations.each do |decl|
        case decl
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          name = decl.name.to_s
          collect(decl.members, name.start_with?("::") ? name : "#{parent}::#{name}", index)
        when RBS::AST::Members::MethodDefinition
          index["#{parent}##{decl.name}"] << decl if decl.instance?
          index["#{parent}.#{decl.name}"] << decl if decl.singleton?
        end
      end
    end

    def unknown?(type)
      case type
      when RBS::Types::Bases::Any, RBS::Types::UntypedFunction then true
      when RBS::Types::Block, RBS::Types::Proc
        unknown?(type.type) || (type.self_type && unknown?(type.self_type)) ||
          (type.is_a?(RBS::Types::Proc) && type.block && unknown?(type.block))
      else type.each_type.any? { unknown?(_1) }
      end
    end

    def match(methods, keys)
      return :forward if keys.include?(:forward)
      return :absent if methods.empty?
      return :ambiguous unless methods.one?

      member = methods.first
      return :overload if member.overloading? || !member.overloads.one?

      method = member.overloads.first.method_type
      fn = method.type
      return :untyped if fn.is_a?(RBS::Types::UntypedFunction)

      types = {}
      fn.required_positionals.each_with_index { |p, i| types[[:required, i]] = p.type }
      fn.optional_positionals.each_with_index { |p, i| types[[:optional, i]] = p.type }
      types[:rest] = fn.rest_positionals.type if fn.rest_positionals
      fn.trailing_positionals.each_with_index { |p, i| types[[:post, i]] = p.type }
      fn.required_keywords.each { |k, p| types[[:keyword, k]] = p.type }
      fn.optional_keywords.each { |k, p| types[[:optional_keyword, k]] = p.type }
      types[:keyword_rest] = fn.rest_keywords.type if fn.rest_keywords
      # The skeleton can accept an implicit block even without an & argument.
      types[:block] = method.block if method.block && (keys.include?(:block) || method.block.required)
      return :shape unless types.size == keys.size && keys.all? { types.key?(_1) }

      types
    end

    def count(root, defs, checked)
      index = Hash.new { |h, k| h[k] = [] }
      Dir.glob("sig/{sigfactory,own_results}/**/*.rbs", base: root).each do |file|
        collect(RBS::Parser.parse_signature(File.read(File.join(root, file))).last, "", index)
      end
      totals = { total: 0, typed: 0, untyped: 0, missing: 0 }
      definitions = totals.dup
      slots = totals.dup
      missing = Hash.new(0)
      defs.each do |key, facts|
        next if facts == :twice || !checked.include?(facts.path) || facts.parameters.empty?

        size = facts.parameters.size
        definitions[:total] += 1
        slots[:total] += size
        result = match(index[key], facts.parameters)
        yield key, facts.parameters, result if block_given?
        if result.is_a?(Symbol) && result != :untyped
          missing[result] += 1
          definitions[:missing] += 1
          slots[:missing] += size
          next
        end
        unknown = result == :untyped ? size : result.values.count { unknown?(_1) }
        definitions[unknown.zero? ? :typed : :untyped] += 1
        slots[:untyped] += unknown
        slots[:typed] += size - unknown
      end
      { definitions:, slots:, missing_definitions: missing }
    end
  end
end
