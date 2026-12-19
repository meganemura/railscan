# frozen_string_literal: true

# Specialise only the normal result of this invocation. The public
# callee may have arbitrary additional callers with unrelated row types.
module PublicProjection
  module_function

  def column(target,key)
    ps = target[:node].parameters&.compact_child_nodes
    return unless ps&.one? && Prism::RequiredKeywordParameterNode === ps.first && ps.first.name == key
    body = target[:node].body
    return unless Prism::StatementsNode === body && body.body.one?
    send = body.body.first
    return unless Prism::CallNode === send && send.name == :map && !send.arguments && !send.safe_navigation? &&
      Prism::LocalVariableReadNode === send.receiver && send.receiver.name == key && Prism::BlockNode === send.block
    params = send.block.parameters
    return unless Prism::BlockParametersNode === params && params.locals.empty? && params.parameters&.compact_child_nodes&.one?
    item = params.parameters.requireds.first
    return unless Prism::RequiredParameterNode === item && send.block.body&.body&.one?
    read = send.block.body.body.first
    return unless Prism::CallNode === read && !read.arguments && !read.block && !read.safe_navigation? &&
      Prism::LocalVariableReadNode === read.receiver && read.receiver.name == item.name && read.receiver.depth.zero?
    read.name
  end

  def solve(rows,spaces,models,index,positions)
    state = {}
    evidence = []
    rows.each do |source|
      owner,kind,name = source[:key]
      next unless kind == :instance && source[:types]&.last == "untyped"
      body = source[:node].body
      next unless Prism::StatementsNode === body && body.body.size == 2
      assign,send = body.body
      next unless Prism::LocalVariableWriteNode === assign && Prism::CallNode === send && !send.receiver && !send.block
      args = ProjectionInputs.keywords(send,assign)
      next unless args&.one?
      key,ref = args.first
      next unless Prism::LocalVariableReadNode === ref && ref.name == assign.name
      next if assign.value.breadth_first_search { |n| Prism::ReturnNode === n || Prism::BlockNode === n || Prism::RescueModifierNode === n }
      fact = ProjectionInputs.projected(assign.value,models,source[:path],positions)
      next unless fact && ArrayReader.reached?(positions,source[:path],send,"#{owner}##{send.name}")
      group = spaces[owner.delete_prefix("::")]
      next unless group&.one? && group.first["prepends"] == []
      defs = group.first["defined_methods"].select { !_1["singleton"] && _1["name"] == send.name.to_s }
      next unless defs.one? && defs.first["parameters"] == [["keyreq",key.to_s]]
      target = rows.find { _1[:key] == [owner,:instance,send.name] && _1[:member] }
      next unless target && (attr = column(target,key))
      proof = fact.merge(caller:source[:key],path:source[:path],sha:source[:sha],site:source[:site],target:target[:key],
        target_sha:target[:sha],target_site:target[:site],key:,attr:,reason:"not selected",
        requires:"normal return, unchanged query, standard Relation#map and generated column reader, no dispatch override")
      evidence << proof
      next unless fact[:keys].include?(attr.to_s)
      proof[:reason] = "missing or incompatible attribute contract"
      model = models.find { _1["name"] == fact[:model] }
      attrs = model["attributes"].select { _1["name"] == attr.to_s }
      next unless attrs.one? && (type = attrs.first["reads"]) && Inventory.concrete?(type)
      reader = index[["::#{model['name']}",:instance,attr]]
      next unless reader.one? && reader.first.last.overloads.one?
      result = reader.first.last.overloads.first.method_type.type.return_type.to_s
      next unless result == (attrs.first["null"] ? "#{type}?" : type)
      value = "::Array[#{result}]"
      next unless RBS::Parser.parse_type(value)
      state[[owner,:return,name]] = value
      proof.merge!(attribute:attrs.first,reader:reader.first.last.location.source,value:,reason:nil)
    end
    [state,evidence]
  end
end
