# frozen_string_literal: true
require_relative "schema_pairs"

# Conditional specialization of a map over a data-constructor map.
# The receiver collection must be known at the caller, not inferred
# merely from using a public parameter as an Enumerable.
module MapReceiverChain
  module_function
  def unary_map(node)
    return unless Prism::CallNode === node && node.name == :map && !node.arguments && !node.safe_navigation?
    block = node.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    params = block.parameters
    return unless Prism::BlockParametersNode === params && params.parameters&.compact_child_nodes&.one?
    return unless Prism::RequiredParameterNode === params.parameters.requireds.first
    return if block.breadth_first_search { |n| %i[break_node next_node return_node redo_node].include?(n.type) }
    [params.parameters.requireds.first.name,block.body.body.first]
  end

  def producer(row)
    fn = row[:fn]
    return unless row[:key][1] == :singleton && fn.parameters&.compact_child_nodes&.one?
    formal = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === formal
    body = fn.body
    if Prism::BeginNode === body
      return if body.rescue_clause || body.else_clause
      body = body.statements
    end
    return unless Prism::StatementsNode === body
    return if fn.breadth_first_search { |n| Prism::ReturnNode === n ||
      (n.type.to_s.start_with?("local_variable_") && n.name == formal.name && !n.is_a?(Prism::LocalVariableReadNode)) }
    map = body.body.last
    block = unary_map(map) or return
    return unless Prism::LocalVariableReadNode === map.receiver && map.receiver.name == formal.name
    ctor = block.last
    return unless Prism::CallNode === ctor && ctor.name == :new && Prism::ConstantReadNode === ctor.receiver
    tree = Prism.parse_file(row[:path])
    return unless Digest::SHA256.file(row[:path]).hexdigest == row[:digest]
    owners = tree.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == row[:key].first }
    return unless owners.one?
    defs = owners.first.body.body.grep(Prism::ConstantWriteNode).select { _1.name == ctor.receiver.name }
    return unless defs.one?
    factory = defs.first.value
    return unless Prism::CallNode === factory && factory.name == :define && factory.receiver&.slice == "Data"
    row.except(:fn).merge(map:NormalTailGraph.site(row,map),variable:block.first,
      data:defs.first.location.start_offset,element:"::#{row[:key].first}::#{ctor.receiver.name}")
  end

  def chain(row,rows,models,results)
    owner,kind,_ = row[:key]
    return unless kind == :singleton && models.include?(owner)
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body && !fn.breadth_first_search { |n| Prism::ReturnNode === n }
    map = fn.body.body.last
    block = unary_map(map) or return
    call = map.receiver
    return unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero?
    pos = fn.parameters&.requireds&.index { _1.name == arg.name } or return
    return if fn.breadth_first_search { |n| n.type.to_s.start_with?("local_variable_") &&
      n.name == arg.name && !n.is_a?(Prism::LocalVariableReadNode) }
    target = rows[[call.receiver.name.to_s,:singleton,call.name]] or return
    inner = producer(target) or return
    fluent = block.last
    return unless Prism::CallNode === fluent && !fluent.block && !fluent.safe_navigation? && !fluent.attribute_write?
    ctor = fluent.receiver
    return unless Prism::CallNode === ctor && !ctor.receiver && ctor.name == :new &&
      ctor.arguments&.arguments&.one? && Prism::KeywordHashNode === ctor.arguments.arguments.first
    proof = results[[owner,:instance,fluent.name]]
    return unless proof && proof[:types] == ["self"]
    row.except(:fn).merge(map:NormalTailGraph.site(row,map),fluent:NormalTailGraph.site(row,fluent),
      inner:,proof:,input:pos,variable:block.first,types:["::Array[::#{owner}]"],verified:false,
      assumes:["ordinary Enumerable#map on both receivers","exact Data and AR constructors",
        "stable local bindings and receiver dispatch","normal return including cleanup"])
  end
end

module MapReceiverChain
  module_function
  def specialize(proof,row,rows,models,seeds)
    owner,kind,name = proof[:key]
    return [] unless row[:key].take(2) == [owner,kind] && Prism::StatementsNode === row[:fn].body
    target = rows.fetch(proof[:key])
    params = target[:fn].parameters
    return [] unless params.requireds == params.compact_child_nodes
    nodes = [row[:fn].body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).filter_map do |site|
      next unless !site.receiver && site.name == name && !site.block
      args = site.arguments&.arguments
      next unless args && args.size == params.requireds.size && args.none? { |a| Prism::SplatNode === a }
      collection = args.fetch(proof[:input])
      case collection
      when Prism::ArrayNode
        input = {kind: :array}
      when Prism::CallNode
        next unless collection.name == :where && Prism::ConstantReadNode === collection.receiver &&
          models.include?(collection.receiver.name.to_s) && collection.arguments&.arguments&.one? &&
          Prism::KeywordHashNode === collection.arguments.arguments.first
        input = {kind: :relation,model:collection.receiver.name.to_s}
      else next
      end
      arguments = {}
      args.each_with_index do |arg,i|
        if Prism::LocalVariableReadNode === arg
          write = ReuseSources.single_write(row[:fn],arg.name) or next
          next unless write.location.end_offset < site.location.start_offset
          next if nodes.any? { |n| n.respond_to?(:name) && n.name == arg.name && n.type.to_s.end_with?("parameter_node") }
          arg = write.value
        end
        next unless Prism::CallNode === arg && Prism::ConstantReadNode === arg.receiver &&
          !arg.arguments && !arg.block && !arg.safe_navigation?
        source = seeds[[arg.receiver.name.to_s,:singleton,arg.name]] or next
        arguments[params.requireds.fetch(i).name] = source.merge(site:NormalTailGraph.site(row,arg))
      end
      parent = nodes.grep(Prism::CallNode).find { _1.receiver == site }
      first = parent && parent.name == :first && !parent.arguments && !parent.block
      {chain:proof,site:NormalTailGraph.site(row,site),input:,arguments:,
        first:first ? ["::#{owner}","nil"] : nil,verified:false,
        assumes:["no mutation of projected hash contents","ordinary AR where and Array#first","no hidden local writes"]}
    end
  end
end
