# frozen_string_literal: true
module OmittedDefaults
  module_function
  def domain(value)
    case value
    when Prism::TrueNode then "true"
    when Prism::FalseNode then "false"
    when Prism::StringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::SymbolNode then "::Symbol"
    end
  end

  def solve(rows,calls,excluded,spaces)
    state = {}
    proof = []
    return [state,proof] if calls.any? { _1.receiver && !_1.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/) }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name == :initialize && row[:member]
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && !excluded.include?(owner.delete_prefix("::"))
      next if ns.first["defined_methods"].any? { _1["singleton"] && _1["name"] == "new" }
      args = row[:node].parameters
      next unless args && !args.rest && !args.keyword_rest && args.posts.empty?
      incoming = calls.select { _1.reached.include?("#{owner}.new") || _1.receiver_type == "singleton(#{owner})" }
      next unless incoming.any? && incoming.all? { _1.kind == "typed" && _1.reached == ["#{owner}.new"] &&
        !_1.spread && _1.keywords.empty? && _1.arguments.size.between?(args.requireds.size,args.requireds.size+args.optionals.size) }
      fn = row[:member].overloads.first.method_type.type
      args.keywords.grep(Prism::OptionalKeywordParameterNode).each do |kw|
        type = domain(kw.value)
        next unless type && fn.optional_keywords[kw.name]&.type.to_s == "untyped"
        key = [owner,:default_keyword,kw.name]
        state[key] = type
        proof << {key:,source:row.values_at(:path,:sha,:site),value:kw.value.slice,offset:kw.location.start_offset,
          incoming:incoming.map(&:to_h),requires:"complete constructor and direct initializer callers incl external/history, ordinary new and super, no injected keywords or overrides; recompute on any dispatch change"}
      end
    end
    [state,proof]
  end
end
