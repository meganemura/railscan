require_relative "forward_catalog"
app,base,out=ARGV
entries=JSON.parse(pin("#{base}/actual.json","05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"))
def descendants(n)
  all=[n]
  all.each { |x| all.concat(x.compact_child_nodes) }
  all
end
def lower(n,store)
  case n
  when nil then "skip"
  when Prism::StatementsNode
    n.body.map { |x| lower(x,store) }.reduce { |a,b| {seq:{a:a,b:b}} }
  when Prism::BreakNode
    raise "valued" if n.arguments
    "bare"
  when Prism::IfNode,Prism::UnlessNode
    cond=lower(n.predicate,store)
    yes=lower(n.statements,store)
    other=Prism::IfNode===n ? n.subsequent : n.else_clause
    no=lower(other,store)
    yes,no=no,yes if Prism::UnlessNode===n
    {guard:{cond:cond,yes:yes,no:no}}
  when Prism::ElseNode
    lower(n.statements,store)
  else
    deny=%i[break_node return_node next_node retry_node redo_node block_node lambda_node rescue_node ensure_node]
    raise "unsupported" if descendants(n).any? { |x| deny.include?(x.type) }
    key=[n.location.start_offset,n.location.end_offset,Digest::SHA256.hexdigest(n.slice)].join("/")
    raise if store.key?(key)
    store[key]=[n.type,n.slice]
    {effect:{key:key}}
  end
end
items=[18,948,951].zip([:each,:reverse_each,:each]).map do |slot,name|
  key,_=entries.fetch(slot)
  (_,_,method),file,hash,(_,lo,hi),_=JSON.parse(key)
  tree=Prism.parse(pin("#{app}/#{file}",hash))
  raise unless tree.success?
  node=descendants(tree.value).grep(Prism::DefNode).find { |d| d.location.start_offset==lo && d.location.end_offset==hi }
  raise unless node.name.to_s==method
  calls=descendants(node).grep(Prism::CallNode).select do |x|
    x.name==name && Prism::BlockNode===x.block && descendants(x.block).grep(Prism::BreakNode).one?
  end
  raise unless calls.one?
  facts={}
  ir=lower(calls.first.block.body,facts)
  {slot:slot,identity:key,call:name,params:calls.first.block.parameters.slice,ir:ir,facts:facts}
end
file="#{out}/effects.json"
File.write(file,JSON.generate(items.map { |i| i[:ir] }))
log,status=Open3.capture2e("lean","--run","#{__dir__}/BareEffect.lean",file)
raise log unless status.success?
deps=JSON.parse(log.lines.last)
raise unless deps.size==items.size
items.zip(deps).each do |i,ks|
  raise unless i[:facts].keys.sort==ks.sort
  p [i[:slot],i[:params],ks.size]
end
File.write("#{out}/summaries.json",JSON.generate(items))
# A matching digest identifies a pending premise, never proof of the premise.
def depends?(keys,available)
  keys.all? { |k| available.key?(k) && Digest::SHA256.hexdigest(available[k].last)==k.split("/").last }
end
items.zip(deps).each do |i,ks|
  facts=i[:facts]
  raise unless depends?(ks,facts)
  ks.each do |k|
    raise if depends?(ks,facts.except(k)) || depends?(ks,facts.merge(k=>[:integer_node,"1"]))
  end
end
['break 1','x = loop { break }','return 3','foo { next }'].each do |src|
  t=Prism.parse("def f; [1].each { #{src} }; end")
  raise unless t.success?
  n=descendants(t.value).grep(Prism::BlockNode).first.body
  begin
    lower(n,{})
    raise "accepted"
  rescue RuntimeError => e
    raise unless %w[valued unsupported].include?(e.message)
  end
end
