# frozen_string_literal: true

module FreshTuple
  module_function

  def solve(rows,positions,state)
    results = {}
    origins = []
    polymorphic = {}
    reverse = Hash.new { |h,k| h[k] = [] }
    rows.each do |row|
      next unless ["::Array[untyped]","untyped"].include?(row[:types]&.last)
      owner,kind,name = row[:key]
      next if name == :initialize || (kind == :instance && state.key?([owner,:return,name]))
      b = row[:node].body
      next unless Prism::StatementsNode === b && b.body.one?
      expr = b.body.first
      key = [owner,:fresh_tuple,[kind,name]]
      source = row.values_at(:key,:sha,:path,:site)
      if kind == :singleton && Prism::ArrayNode === expr && expr.elements.size >= 2
        args = row[:node].parameters&.requireds || []
        next unless args.all? { Prism::RequiredParameterNode === _1 }
        dependencies = expr.elements.map do |n|
          next unless Prism::LocalVariableReadNode === n && n.depth.zero?
          i = args.index { _1.name == n.name }
          [owner,:class_arg,[name,i]] if i
        end
        types = dependencies.map { state[_1] }
        next unless types.all? { _1 && Inventory.concrete?(_1) }
        if ENV["TUPLE_BOUND"] == "1" && types.first.include?(" | ") && dependencies.first.last.last == 0 &&
            dependencies.count(dependencies.first) == 1 && row[:member].overloads.first.method_type.type_params.empty?
          polymorphic[key] = types.first
          results[[owner,:tuple_bound,name]] = types.first
          types = ["Item",*types.drop(1)]
        end
        type = "[#{types.map { |t| "(#{t})" }.join(', ')}]"
        next unless RBS::Parser.parse_type(type)
        results[key] = type
        origins << {key:,source:,dependencies:,types:,requires:"fresh array at return; no later mutation assumed in consumers"}
      elsif CountRegion.ordinary?(expr) && expr.arguments&.arguments&.all? { Prism::LocalVariableReadNode === _1 || Prism::SelfNode === _1 || Prism::StringNode === _1 }
        next unless !expr.receiver || Prism::ConstantReadNode === expr.receiver
        target = expr.receiver ? "::#{expr.receiver.name}" : owner
        next unless expr.receiver || kind == :singleton
        decl = "#{target}.#{expr.name}"
        next unless ArrayReader.reached?(positions,row[:path],expr,decl)
        actual = expr.arguments.arguments.first
        if kind == :singleton && Prism::LocalVariableReadNode === actual
          index = row[:node].parameters&.requireds&.index { _1.respond_to?(:name) && _1.name == actual.name }
          actual_type = state[[owner,:class_arg,[name,index]]] if index
        end
        reverse[[target,:fresh_tuple,[:singleton,expr.name]]] << [key,source,decl,actual_type]
      end
    end
    queue = results.keys
    queue.each do |callee|
      reverse[callee].each do |key,source,decl,actual_type|
        next if results.key?(key)
        value = results.fetch(callee)
        if (bound = polymorphic[callee])
          substitution = bound.split(" | ").include?(actual_type) ? actual_type : bound
          value = value.sub("[(Item),","[(#{substitution}),")
        end
        results[key] = value
        origins << {key:,source:,callee:,decl:,actual_type:,value:,requires:"unique dispatch; identical normal result, no mutation before return"}
        queue << key
      end
    end
    [results,origins]
  end
end
