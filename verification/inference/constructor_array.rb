# frozen_string_literal: true

module ConstructorArray
  module_function
  # Only an immediate local assignment followed by the constructor.
  # Reject non-local exits and any intervening alias or reassignment.
  def selected(call,i,rows,facts,index)
    candidates = rows.select do |r|
      r[:path] == call.path && r[:key][1] == :instance &&
        r[:site].first <= call.line && r[:node].location.end_line >= call.line
    end
    return unless candidates.one?
    r = candidates.first
    body = r[:node].body
    return unless Prism::StatementsNode === body && body.body.size == 2
    assign,send = body.body
    # The assignment may skip new. On its executed edge the argument
    # binding is unchanged. This says nothing about the cached value.
    guard = nil
    if ENV["CTOR_CACHE"] == "1" && Prism::InstanceVariableOrWriteNode === send
      guard = {field:send.name,offset:send.location.start_offset,edge:"falsey prior value"}
      send = send.value
    end
    return unless Prism::LocalVariableWriteNode === assign && Prism::CallNode === send &&
      send.name == :new && send.location.start_line == call.line && Prism::ConstantReadNode === send.receiver &&
      !send.block && send.arguments&.arguments&.size == 2
    first,second = send.arguments.arguments
    return unless i == 1 && Prism::SelfNode === first && Prism::LocalVariableReadNode === second && second.name == assign.name
    sel = assign.value
    return unless Prism::CallNode === sel && sel.name == :select && !sel.arguments && !sel.safe_navigation? && Prism::BlockNode === sel.block
    receiver = sel.receiver
    return unless Prism::CallNode === receiver && !receiver.receiver && !receiver.arguments && !receiver.block
    return if sel.block.breadth_first_search { |n| %i[break_node return_node redo_node retry_node rescue_modifier_node].include?(n.type) }
    owner = r[:key].first
    model = facts.fetch("models").select { "::#{_1['name']}" == owner }
    return unless model.one?
    associations = model.first.fetch("associations").select { _1["name"] == receiver.name.to_s }
    return unless associations.one?
    assoc = associations.first
    return unless assoc.values_at("held","collection","macro") == [false,true,"has_many"]
    element = "::#{assoc.fetch('model')}"
    proxy = "#{element}::ActiveRecord_Associations_CollectionProxy"
    readers = index[[owner,:instance,receiver.name]]
    methods = index[[proxy,:instance,:select]]
    return unless readers.one? && methods.one? && readers.first.last.overloads.one?
    read = readers.first.last.overloads.first.method_type.type.return_type
    parts = RBS::Types::Intersection === read ? read.types : [read]
    return unless parts.any? { _1.to_s == proxy }
    return if parts.any? { |t| t.to_s != proxy && !index[[t.to_s,:instance,:select]].empty? }
    contract = methods.first.last.overloads.map(&:method_type).select { _1.location.source == "() { (#{element}) -> boolish } -> ::Array[#{element}]" }
    return unless contract.one?
    {type:"::Array[#{element}]",contract:contract.first.location.source,reader:read.to_s,assoc:,guard:,path:r[:path],sha:r[:sha],
      expression:sel.slice,requires:"standard block select, no extension override or nonlocal escape, stable array contents"}
  end

  def column(calls,i,rows,facts,index,models)
    proofs = calls.map do |c|
      next unless c.kind == "typed" && !c.spread && c.arguments.size > i
      tag,type = c.arguments[i]
      if tag == "array" && models.any? { |m| type == "::Array[#{m}]" }
        {type:,literal:true}
      elsif tag == "lvar" && (proof = selected(c,i,rows,facts,index))
        proof if type == proof[:type] || type == "untyped"
      end
    end
    return if proofs.include?(nil) || proofs.map { _1[:type] }.uniq.size != 1
    proofs
  end
end
