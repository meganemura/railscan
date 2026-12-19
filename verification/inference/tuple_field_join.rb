# frozen_string_literal: true
require_relative "normal_inputs"
require_relative "tuple_escape"

module TupleFieldJoin
  module_function
  def helper(fn)
    return unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body
    return if fn.body.breadth_first_search { |n| Prism::ReturnNode === n }
    rows = NormalInputs.exits(fn.body.body.last,{}) or return
    {digest:Digest::SHA256.hexdigest(fn.slice),name:fn.name,rows:,types:rows.flat_map { _1[:types] }.uniq}
  end

  def fields(source,dispatch,closed:)
    return {} unless closed
    tree = Prism.parse(source)
    return {} unless tree.success? && tree.value.statements.body.one?
    klass = tree.value.statements.body.first
    return {} unless Prism::ClassNode === klass && Prism::StatementsNode === klass.body
    nodes = [klass]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    columns = TupleColumns.derive(nodes)
    return {} if nodes.grep(Prism::CallNode).any? { %i[instance_variable_set remove_instance_variable].include?(_1.name) }
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") && !(_1.is_a?(Prism::InstanceVariableReadNode)) }
    digest = Digest::SHA256.hexdigest(source)
    writes.group_by(&:name).filter_map do |field,list|
      next unless list.any? { columns.key?(_1) }
      edges = list.map do |write|
        next unless Prism::InstanceVariableWriteNode === write
        value = write.value
        if (column = columns[write])
          {types:[column[:type]],column:}
        elsif (type = ControllerLiterals.literal(value))
          {types:[type],literal:value.location.start_offset}
        elsif Prism::CallNode === value && !value.arguments && !value.block && !value.safe_navigation? &&
              Prism::ConstantReadNode === value.receiver
          key = [digest,value.location.start_offset,value.receiver.name,value.name]
          target = dispatch[key]
          next unless target && target[:name] == value.name
          {types:target[:types],key:,target:}
        end
      end
      next if edges.any?(&:nil?)
      types = (edges.flat_map { _1[:types] }+["nil"]).uniq
      [field,{digest:,edges:,type:types.join(" | "),verified:false,
        requires:"all writes and exact singleton dispatch closed across hosts, standard tuple unpacking, no reflective mutation"}]
    end.to_h
  end
end
