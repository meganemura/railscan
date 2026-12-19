# frozen_string_literal: true
require_relative "reuse_binding"

module ReuseSources
  module_function

  def single_write(fn,name)
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes = nodes.select { |n| n.type.to_s.start_with?("local_variable_") &&
      !n.is_a?(Prism::LocalVariableReadNode) && n.name == name }
    return unless writes.one? && Prism::LocalVariableWriteNode === writes.first &&
      fn.body.body.include?(writes.first)
    writes.first
  end

  def finder(node,method,models)
    return unless RecordReuse.plain?(node,method) && Prism::ConstantReadNode === node.receiver &&
      node.arguments&.arguments&.one? && Prism::KeywordHashNode === node.arguments.arguments.first
    model = node.receiver.name.to_s
    model if models.include?(model)
  end

  def from_local(wrapper,summary,relations,models)
    fn = wrapper[:fn]
    return unless Prism::StatementsNode === fn.body
    call = fn.body.body.last
    return unless RecordReuse.plain?(call,summary[:method].last) && call.arguments&.arguments&.one?
    hash = call.arguments.arguments.first
    return unless Prism::KeywordHashNode === hash || Prism::HashNode === hash
    attr = hash.elements.find { |pair| Prism::AssocNode === pair && Prism::SymbolNode === pair.key &&
      pair.key.unescaped.to_sym == summary[:field] }
    return unless attr && Prism::LocalVariableReadNode === attr.value && attr.value.depth.zero?
    assignment = single_write(fn,attr.value.name) or return
    reader = assignment.value
    return unless Prism::CallNode === reader && !reader.arguments && !reader.block && !reader.safe_navigation? &&
      Prism::LocalVariableReadNode === reader.receiver
    write = single_write(fn,reader.receiver.name) or return
    return unless write.location.start_offset < assignment.location.start_offset
    model = finder(write.value,:find_by,models) or return
    one = ReuseBinding.lookup(relations,model,reader.name,:belongs_to) or return
    many = ReuseBinding.lookup(relations,one[:target],summary[:association],:has_many) or return
    site = NormalTailGraph.site(wrapper,call)
    deps = [one,many,"normal find_by, ordinary nil raises on absent readers, no foreign rebinding",
      "complete helper dispatch, no change to collection elements, ordinary last and single create!"]
    proof = {summary:,element:many[:target],dispatch_complete:true,dependencies:deps,
      origin:NormalTailGraph.site(wrapper,write.value),reader:NormalTailGraph.site(wrapper,reader)}
    RecordReuse.specialize(wrapper,summary,{site=>proof},blocks:true)
  end

  def callback(row,entry,models,assumption)
    fn = row[:fn]
    return unless assumption && assumption[:digest] == row[:digest] && assumption[:entry] == entry &&
      assumption[:before] == fn.name && assumption[:dependencies]&.any? &&
      %i[mandatory same_receiver stable].all? { assumption[_1] == true }
    return unless Prism::StatementsNode === fn.body && !fn.parameters
    write = fn.body.body.last
    return unless Prism::InstanceVariableWriteNode === write
    return if fn.body.breadth_first_search { |n| Prism::ReturnNode === n }
    model = finder(write.value,:find_by!,models) or return
    {type:model,field:write.name,write:write.location.start_offset,assumption:,verified:false}
  end
end
