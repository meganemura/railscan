# frozen_string_literal: true

module TupleColumns
  module_function

  def derive(nodes)
    reads = {}
    nodes.grep(Prism::CallNode).each do |call|
      next unless call.name == :each && !call.arguments && Prism::ArrayNode === call.receiver
      block = call.block
      next unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters &&
        Prism::StatementsNode === block.body
      params = block.parameters.parameters
      next unless params && params.requireds.size >= 2 && params.requireds == params.compact_child_nodes &&
        params.requireds.all? { Prism::RequiredParameterNode === _1 }
      names = params.requireds.map(&:name)
      next unless names.uniq == names && block.parameters.locals.empty?
      tuples = call.receiver.elements
      next if tuples.empty? || !tuples.all? { Prism::ArrayNode === _1 && _1.elements.size == names.size &&
        _1.elements.none? { |n| Prism::SplatNode === n } }
      tree = [block.body]
      tree.each { tree.concat(_1.compact_child_nodes) }
      block.body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
        read = write.value
        next unless Prism::LocalVariableReadNode === read && read.depth.zero? && (i = names.index(read.name))
        next if tree.any? { _1.respond_to?(:name) && _1.name == read.name && !(Prism::LocalVariableReadNode === _1) }
        cells = tuples.map { _1.elements.fetch(i) }
        types = cells.map { ControllerLiterals.literal(_1) }.uniq
        next unless types.size == 1 && types.first
        reads[write] = {type:types.first,column:i,parameter:read.name,each:call.location.start_offset,
          cells:cells.map { _1.location.start_offset }}
      end
    end
    reads
  end
end

module TupleColumns
  module_function

  def contract(type,method)
    return unless %w[::Integer ::Symbol ::String].include?(type)
    path = RBS::EnvironmentLoader::DEFAULT_CORE_ROOT / "#{type.delete_prefix('::').downcase}.rbs"
    source = path.read
    @cache ||= {}
    sha = Digest::SHA256.hexdigest(source)
    members = @cache[sha] ||= RBS::Parser.parse_signature(source).last.select { _1.name.to_s == type.delete_prefix("::") }.flat_map(&:members)
    methods = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == method && _1.kind == :instance }
    aliases = members.grep(RBS::AST::Members::Alias).select { _1.new_name == method && _1.kind == :instance }
    if methods.empty? && aliases.one?
      methods = members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == aliases.first.old_name && _1.kind == :instance }
    end
    return unless methods.one?
    signatures = methods.first.overloads.map { _1.method_type }.select { _1.to_s.start_with?("() -> ") && !_1.block }
    return unless signatures.one?
    value = signatures.first.type.return_type.to_s.delete_prefix("::")
    ["::#{value}",path.basename.to_s,sha,methods.first.location.source] if %w[String Integer Symbol].include?(value)
  end
end

module TupleColumns
  module_function

  def helpers(local,rows,positions)
    result = {}
    local.each do |caller|
      nodes = [caller[:node]]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::InstanceVariableWriteNode).each do |write|
        call = write.value
        next unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver &&
          !call.block && !call.arguments && !call.safe_navigation?
        name = "::#{call.receiver.name}"
        target = rows.select { _1[:key] == [name,:singleton,call.name] }
        next unless target.one? && target.first[:types]&.size == 1
        decl = "#{name}.#{call.name}"
        next unless ArrayReader.reached?(positions,caller[:path],call,decl)
        type = target.first[:types].last
        match = /\A\(?::(Symbol|String|Integer)(?: \| nil)?\)?\z/.match(type)
        next unless match
        result[write] = {type:"::#{match[1]}",decl:,signature:type,callee:target.first.values_at(:path,:site,:sha),
          caller:caller.values_at(:path,:site,:sha),offset:call.location.start_offset}
      end
    end
    result
  end
end
