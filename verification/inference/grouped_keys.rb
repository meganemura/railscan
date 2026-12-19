# frozen_string_literal: true
require_relative "association_keys"

module GroupedKeys
  module_function

  def condition(node)
    if Prism::LocalVariableReadNode === node
      return [node.name,nil]
    end
    return unless Prism::CallNode === node && !node.arguments && !node.block && Prism::LocalVariableReadNode === node.receiver
    [node.receiver.name,node.name]
  end

  def shape(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 4
    counts,groups,each,tail = fn.body.body
    return unless [counts,groups].all? { Prism::LocalVariableWriteNode === _1 && BatchFold.empty?(_1.value) }
    return unless Prism::CallNode === each && each.name == :each && !each.safe_navigation? && !each.arguments
    return unless CountRegion.ordinary?(each.receiver) && !each.receiver.receiver && !each.receiver.arguments
    row = Histogram.params(each.block,1)&.first or return
    return unless each.block.body.body.size == 4
    skip,zero,inc,guard = each.block.body.body
    return unless Prism::IfNode === skip && !skip.subsequent && skip.statements&.body&.one? &&
      Prism::NextNode === skip.statements.body.first && !skip.statements.body.first.arguments
    test = skip.predicate
    return unless CountRegion.ordinary?(test) && test.name == :== && test.arguments&.arguments&.one? &&
      Prism::IntegerNode === test.arguments.arguments.first && AssociationKeys.extractor(test.receiver,row)
    return unless Prism::IndexOrWriteNode === zero && Prism::IndexOperatorWriteNode === inc && inc.binary_operator == :+
    return unless [zero,inc].each_with_index.all? { |n,i| Prism::IntegerNode === n.value && n.value.value == i }
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.size == 2
    predicate = condition(guard.predicate) or return
    return unless fn.parameters&.requireds&.one? && fn.parameters.requireds.first.name == predicate.first &&
      fn.parameters.compact_child_nodes == fn.parameters.requireds && [predicate.first,row,counts.name,groups.name].uniq.size == 4
    init,push = guard.statements.body
    return unless Prism::IndexOrWriteNode === init && Prism::ArrayNode === init.value && init.value.elements.empty?
    return unless CountRegion.ordinary?(push) && push.name == :push && push.arguments&.arguments&.one?
    read = push.receiver
    return unless CountRegion.ordinary?(read) && read.name == :[]
    keys = [zero,inc,init,read].each_with_index.map do |node,i|
      local = node.receiver
      return unless Prism::LocalVariableReadNode === local && local.name == (i < 2 ? counts.name : groups.name) && local.depth == 1
      return unless node.arguments&.arguments&.one? && !node.block
      expr = node.arguments.arguments.first
      pair = AssociationKeys.extractor(expr,row) or return
      return unless pair.last
      expr
    end
    return unless keys.map { _1.receiver.name }.uniq.one?
    map = CountRegion.ordinary?(tail) && tail.name == :join ? tail.receiver : tail
    return unless Prism::CallNode === map && map.name == :map && !map.safe_navigation? && !map.arguments
    key = Histogram.params(map.block,1)&.first or return
    sort = map.receiver
    return unless CountRegion.ordinary?(sort) && sort.name == :sort && !sort.arguments
    list = sort.receiver
    return unless CountRegion.ordinary?(list) && list.name == :keys && !list.arguments && RecordFold.local?(list.receiver,counts.name)
    {counts:,groups:,each:,keys:,push:,predicate:,map:,key:,guard:,row:}
  end
end

module GroupedKeys
  def self.lookup?(node,hash,key)
    CountRegion.ordinary?(node) && node.name == :[] && Prism::LocalVariableReadNode === node.receiver &&
      node.receiver.name == hash && node.receiver.depth == 1 && node.arguments&.arguments&.one? &&
      RecordFold.local?(node.arguments.arguments.first,key)
  end

  def self.derive(fn,owner,model,rows,boot,normal_only:false)
    plan = shape(fn) or return
    return if fn.receiver
    map,key = plan.values_at(:map,:key)
    return unless boot && fn.body.body.last == map && map.block.body.body.one? && (normal_only || !plan[:predicate].last)
    return unless Prism::RequiredParameterNode === fn.parameters.requireds.first
    return if [plan[:counts].name,plan[:groups].name,plan[:predicate].first].include?(key)
    branch = map.block.body.body.first
    return unless Prism::IfNode === branch && condition(branch.predicate) == plan[:predicate] &&
      Prism::ElseNode === branch.subsequent && branch.statements&.body&.one? && branch.subsequent.statements&.body&.one?
    size = branch.statements.body.first
    outcome = :exception
    if Prism::ParenthesesNode === size && Prism::StatementsNode === size.body && size.body.body.one?
      size = size.body.body.first
    end
    if Prism::RescueModifierNode === size
      return unless normal_only && Prism::NilNode === size.rescue_expression
      outcome = :rescued_nil
      size = size.expression
    end
    return unless Prism::CallNode === size && size.name == :size && !size.arguments && !size.block &&
      lookup?(size.receiver,plan[:groups].name,key) && lookup?(branch.subsequent.statements.body.first,plan[:counts].name,key)
    if size.safe_navigation?
      return unless normal_only && outcome == :exception
      outcome = :safe_nil
    end
    outcome = :covered unless normal_only
    result = [:rescued_nil,:safe_nil].include?(outcome) ? "::Array[::Integer?]" : "::Array[::Integer]"
    item = plan[:row]
    value = plan[:push].arguments.arguments.first
    return unless AssociationKeys.extractor(value,item) && value.name != :to_s
    klass = model.fetch("name")
    field = plan[:keys].first.receiver.name
    attrs = model.fetch("attributes").select { _1["name"] == field.to_s }
    return unless attrs.one? && attrs.first["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
    raw = attrs.first["reads"]
    return unless raw&.match?(/\A::(Integer|String)\??\z/)
    each = plan[:each]
    edges = [[each.receiver,"::#{owner}##{each.receiver.name}"],[each,"::#{klass}::ActiveRecord_Associations_CollectionProxy#each"],
      [value,"::#{klass}##{value.name}"],[map.receiver.receiver,"::Hash#keys"],[map.receiver,"::Array#sort"],[map,"::Array#map"]]
    plan[:keys].each do |expr|
      edges << [expr.receiver,"::#{klass}##{field}"]
      edges << [expr,"#{raw.delete_suffix("?")}#to_s"]
    end
    witnesses = edges.map { |n,t| TxNormal.match(n,rows,t) or return }
    {result:,outcome:,normal_only:,boot:,witnesses:,sha:Digest::SHA256.hexdigest(fn.slice),verified:false,
     guard:[plan[:guard].predicate.location.start_offset,branch.predicate.location.start_offset],
     requires:["standard nil.to_s, Hash and Array primitives, stable key within iteration, no alias writes",normal_only ? "predicate may change; standard nil dispatch and rescue semantics, no external access to fresh hashes" : "same captured local flag; on true every counted key has a group"]}
  end
end

module GroupedKeys
  def self.first(fn,producer,owner,model,rows,boot)
    proof = derive(producer,owner,model,rows,boot) or return
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    read = fn.body.body.first
    return unless CountRegion.ordinary?(read) && read.name == :first && !read.arguments
    call = read.receiver
    return unless CountRegion.ordinary?(call) && call.name == producer.name && !call.receiver && call.arguments&.arguments&.one?
    return unless [Prism::TrueNode,Prism::FalseNode].include?(call.arguments.arguments.first.class)
    edge = TxNormal.match(call,rows,"::#{owner}##{producer.name}") or return
    first = TxNormal.match(read,rows,"::Array#first") or return
    {result:"::Integer?",proof:,edge:,first:,verified:false,sha:Digest::SHA256.hexdigest(fn.slice)}
  end
end
