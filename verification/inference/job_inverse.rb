# frozen_string_literal: true

# Invert a named predicate domain through an unchanged, singly-used local.
# This is an admissible interface, never an observation of all callers.
module PredicateDomain
  module_function
  def derive(row,index)
    return unless row[:types]&.first == "untyped" && row[:params].size == 1
    node = row[:node]
    arg = node.parameters.requireds.first
    return unless Prism::RequiredParameterNode === arg
    nodes = [node.body].compact
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    uses = nodes.select { _1.class.name.include?("LocalVariable") && _1.respond_to?(:name) && _1.name == arg.name }
    return unless uses.one? && Prism::LocalVariableReadNode === uses.first && uses.first.depth.zero?
    calls = nodes.grep(Prism::CallNode).select do |call|
      next unless [:find_by!, :find_by, :where].include?(call.name) && !call.block && !call.safe_navigation?
      next unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
      args = call.arguments&.arguments
      next unless args&.one? && Prism::KeywordHashNode === args.first && args.first.elements.one?
      pair = args.first.elements.first
      Prism::AssocNode === pair && Prism::SymbolNode === pair.key && pair.value.equal?(uses.first)
    end
    return unless calls.one?
    call = calls.first
    key = call.arguments.arguments.first.elements.first.key.unescaped.to_sym
    owner = "::#{call.receiver.slice.delete_prefix('::')}"
    methods = index[[owner,:singleton,call.name]]
    return unless methods.one?
    choices = methods.first.last.overloads.filter_map do |over|
      f = over.method_type.type
      next unless f.required_positionals.empty? && f.required_keywords.empty? && !over.method_type.block&.required
      f.optional_keywords[key]&.type&.to_s
    end.uniq
    return unless choices.one? && Inventory.concrete?(choices.first)
    {key:,owner:,selector:call.name,site:call.location.start_line,argument:arg.name,type:"(#{choices.first})",
     evidence:methods.first.last.location.source,sha:row[:sha],path:row[:path],decl:row[:decl],
     requires:"matching top-level constant and named predicate overload, stock normalization and casts, all callers use this domain"}
  end

  def apply(rows,source,dest)
    FileUtils.cp_r(source,dest)
    index = Inventory.index(source)
    changes = Hash.new { |h,k| h[k] = [] }
    evidence = rows.filter_map do |row|
      proposal = derive(row,index)
      next unless proposal
      loc = row[:member].overloads.first.method_type.type.required_positionals.fetch(0).type.location
      changes[row[:file]] << [loc.start_pos,loc.end_pos,proposal[:type]]
      proposal
    end
    changes.each do |file,edits|
      path = "#{dest}/#{file}"
      text = File.read(path)
      edits.sort.reverse_each do |a,b,type|
        raise unless text[a...b] == "untyped"
        text[a...b] = type
      end
      RBS::Parser.parse_signature(text)
      File.write(path,text)
    end
    evidence
  end
end
