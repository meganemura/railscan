# frozen_string_literal: true
require_relative "batch_fold"

module Histogram
  module_function

  def params(block,count)
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    args = block.parameters.parameters
    return unless args && args.compact_child_nodes == args.requireds && args.requireds.size == count
    return unless args.requireds.all? { Prism::RequiredParameterNode === _1 }
    return unless Prism::StatementsNode === block.body
    args.requireds.map(&:name)
  end

  def shape(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size >= 3
    init,each,reverse = fn.body.body.last(3)
    return unless Prism::LocalVariableWriteNode === init && BatchFold.empty?(init.value)
    return unless Prism::CallNode === each && each.name == :each && !each.safe_navigation? && !each.arguments
    association = each.receiver
    return unless CountRegion.ordinary?(association) && !association.receiver && !association.arguments
    item = params(each.block,1)&.first or return
    return unless each.block.body.body.size == 2
    seed,inc = each.block.body.body
    return unless Prism::IndexOrWriteNode === seed && Prism::IndexOperatorWriteNode === inc && inc.binary_operator == :+
    keys = [seed,inc].each_with_index.map do |n,i|
      return unless Prism::LocalVariableReadNode === n.receiver && n.receiver.name == init.name && n.receiver.depth == 1
      return unless Prism::IntegerNode === n.value && n.value.value == i && n.arguments&.arguments&.one? && !n.block
      expr = n.arguments.arguments.first
      return unless CountRegion.ordinary?(expr) && RecordFold.local?(expr.receiver,item) && !expr.arguments
      expr
    end
    return unless keys.map(&:name).uniq.one?
    return unless Prism::CallNode === reverse && reverse.name == :reverse_each && !reverse.safe_navigation? && !reverse.arguments
    sort = reverse.receiver
    return unless Prism::CallNode === sort && sort.name == :sort_by && !sort.safe_navigation? && !sort.arguments && RecordFold.local?(sort.receiver,init.name)
    names = params(sort.block,2) or return
    return unless sort.block.body.body.one? && RecordFold.local?(sort.block.body.body.first,names.last)
    pair = params(reverse.block,1)&.first or return
    nodes = [reverse.block.body]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    return if nodes.any? { |n| Prism::ReturnNode === n || Prism::NextNode === n || Prism::RedoNode === n || Prism::BlockNode === n }
    breaks = nodes.grep(Prism::BreakNode)
    return unless breaks.one? && !breaks.first.arguments
    return if nodes.any? { |n| n.type.to_s.start_with?("local_variable_") && n.name == init.name }
    {each:,keys:,association:,sort:,reverse:,pair:,stop:breaks.first}
  end

  def traversal(fn,owner,model,rows,boot)
    plan = shape(fn) or return
    return unless boot && fn.body.body.size == 3
    branch = plan[:reverse].block.body.body
    return unless branch.one? && Prism::IfNode === branch.first && !branch.first.subsequent &&
      branch.first.statements.body == [plan[:stop]]
    test = branch.first.predicate
    return unless CountRegion.ordinary?(test) && test.name == :>= && test.arguments&.arguments&.one? &&
      Prism::IntegerNode === test.arguments.arguments.first
    value = test.receiver
    return unless CountRegion.ordinary?(value) && value.name == :[] && RecordFold.local?(value.receiver,plan[:pair]) &&
      value.arguments&.arguments&.one? && Prism::IntegerNode === value.arguments.arguments.first && value.arguments.arguments.first.value == 1
    item = model.fetch("name")
    key = plan[:keys].first.name.to_s
    edges = [[plan[:association],"::#{owner}##{plan[:association].name}"],
      [plan[:each],"::#{item}::ActiveRecord_Associations_CollectionProxy#each"],
      [plan[:sort],"::Enumerable#sort_by"],[plan[:reverse],"::Array#reverse_each"]]
    plan[:keys].each { edges << [_1,"::#{item}##{key}"] }
    witnesses = edges.map { |site,target| TxNormal.match(site,rows,target) or return }
    {boot:,witnesses:,key:,item:,sha:Digest::SHA256.hexdigest(fn.slice),
     stop:plan[:stop].location.start_offset,verified:false,
     requires:"standard Hash, Integer addition, iteration and sorting, stable generated reader per pair of reads; cached rows can include nil"}
  end

  def derive(fn,owner,model,rows,boot)
    trace = traversal(fn,owner,model,rows,boot) or return
    attrs = model.fetch("attributes").select { _1["name"] == trace[:key] }
    return unless attrs.one? && attrs.first["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
    type = attrs.first["reads"]
    return unless type&.match?(/\A::(String|Integer)\??\z/)
    type = type.delete_suffix("?")+"?"
    trace.merge(result:"::Array[[#{type}, ::Integer]]?",reader:attrs.first.dup)
  end

  def count_read(fn,producer,owner,model,rows,boot)
    trace = traversal(producer,owner,model,rows,boot) or return
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    cursor = fn.body.body.first
    reads = []
    2.times do
      return unless Prism::CallNode === cursor && cursor.name == :last && cursor.safe_navigation? && !cursor.arguments && !cursor.block
      reads << cursor.message_loc.start_offset
      cursor = cursor.receiver
    end
    return unless CountRegion.ordinary?(cursor) && !cursor.receiver && !cursor.arguments && cursor.name == producer.name
    edge = TxNormal.match(cursor,rows,"::#{owner}##{producer.name}") or return
    targets = rows.select { _1[:line] == fn.body.body.first.message_loc.start_line && _1[:name].to_s == "last" }
    return unless targets.size == 2 && targets.all? { [[],["::Array#last"]].include?(_1[:reached]) }
    {result:"::Integer?",trace:,edge:,reads:,verified:false,sha:Digest::SHA256.hexdigest(fn.slice),
     requires:"standard Array#last twice, pair length two and count column preserved until read, including all aliases"}
  end
end
