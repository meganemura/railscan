require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="f187641a0ff1c1a440b95253ca3120732262681099c0789267343317c8469ce5"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="777533d3299666496820270bb42dd0e0389a28e8905214def223cb7526ed2dc5"
rows = Bridge133.inventory(root)
a = JSON.parse(File.read("#{prior}/actual.json"))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
s = "::String"
i = "::Integer"
rel = "::ActiveRecord::Relation"
args = {26=>["::User",i,s],28=>[s],31=>["::String | nil"],33=>[s],130=>["::Domain"],1068=>[i]}
ids = [2,3,9,26,28,29,31,33,55,70,74,84,88,90,92,99,117,130,172,181,182,183,184,185,189,244,281,295,1068]
laws = {
  "dispatch"=>"pinned source, compatible normal input domains, ordinary Rails dispatch, no hidden exits",
  "render"=>"nonstreaming html and template rendering returns String",
  "redirect"=>"default redirect status Integer",
  "avatar"=>"Sponge body String or nil, size Integer, String bytes, File.rename returns Integer",
  "ips"=>"ordinary iptables lines, IPAddr integer encoding, group and filter preserve string arrays",
  "query"=>"standard AR relation or association scopes; empty find_by returns nil",
  "tag"=>"persisted Tag keys Integer, collection proxy is a Relation, memo invariant",
  "hydrator"=>"ordinary CommentVoteHydrator construction",
  "permit"=>"params.permit and any truthy cached value are Parameters",
  "request"=>"request referer and memo string or nil, ordinary route helper, session assignment RHS",
  "user"=>"logged-in user, ordinary dup"
}
raise unless (cut-laws.keys).empty?
calls = {
  render:["render",s],redirect_to:["redirect",i],rename:["avatar",i],presence:["avatar",s,"nil"],
  gsub:["ips",s],reject:["ips","::Hash[::String, ::Array[::String]]"],
  new:["hydrator","::CommentVoteHydrator"],index_by:["tag","::Hash[::Integer, ::Tag]"],
  find_by:["query","::Hat","nil"],touch_all:["query",i],find_by_short_id:["query","::Topic","nil"],
  tag_filter_tags:["tag",rel],referer:["request",s,"nil"],permit:["permit","::ActionController::Parameters"],
  dup:["user","::User"],unban_domain_path:["request",s],update_domain_path:["request",s]
}
%i[includes where order limit].each { calls[_1]=["query",rel] }
plans = ids.map do |id|
  r = rows.find { _1[:slots].last[:index]==id }
  deps=["dispatch"]
  deps << "avatar" if [26,28].include?(id)
  deps << "ips" if [29,31,33].include?(id)
  deps << "tag" if id==295
  deps << "permit" if id==183
  deps << "request" if id==9
  sites=[]
  leaf = ->(*ts) { {leaf:{types:ts}} }
  fork = ->(l,h) { {fork:{left:l,right:h}} }
  tree = lambda do |n|
    case n
    when nil then leaf.call("nil")
    when Prism::StatementsNode then tree.call(n.body.last)
    when Prism::IfNode then fork.call(tree.call(n.statements),tree.call(n.subsequent))
    when Prism::ElseNode then tree.call(n.statements)
    when Prism::BeginNode
      raise if n.ensure_clause || n.else_clause
      t = tree.call(n.statements)
      c = n.rescue_clause
      while c
        t = {attempt:{body:t,handler:tree.call(c.statements)}}
        c=c.subsequent
      end
      t
    when Prism::InstanceVariableWriteNode then {put:{rhs:tree.call(n.value)}}
    when Prism::InstanceVariableOrWriteNode
      old = {99=>[s],184=>["::ActionController::Parameters"],295=>[rel]}.fetch(id)
      {memo:{old:leaf.call(*old),rhs:tree.call(n.value)}}
    when Prism::StringNode then leaf.call(s)
    when Prism::TrueNode then leaf.call("true")
    when Prism::ArrayNode
      raise unless id==33 && n.elements.size==2
      leaf.call("[ ::Integer, ::Integer ]")
    when Prism::CallNode
      if n.name==:[]= && n.attribute_write?
        next({put:{rhs:tree.call(n.arguments.arguments.last)}})
      end
      law,*types=calls.fetch(n.name)
      raise if n.safe_navigation? && !types.include?("nil")
      deps << law
      sites << [n.location.start_offset,n.slice,law]
      leaf.call(*types)
    else raise [id,n.type,n.slice].inspect
    end
  end
  scan = lambda do |n|
    raise n.slice if %i[def_node lambda_node ensure_node].include?(n.type)
    if Prism::ReturnNode===n
      raise if n.arguments && !n.arguments.arguments.one?
      [tree.call(n.arguments&.arguments&.first)]
    else
      n.compact_child_nodes.flat_map { scan.call(_1) }
    end
  end
  b=r[:node].body
  t=scan.call(b).reduce(tree.call(b)) { |rest,e| fork.call(e,rest) }
  {slot:id,tree:t,deps:deps.uniq,sites:sites,body:r[:body]}
end
Dir.mkdir(out)
path="#{out}/trees.json"
File.write(path,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,path)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,bound|
  id=p[:slot]
  r=rows.find { _1[:slots].last[:index]==id }
  owner,side,name=r[:key]
  types=args.fetch(id,[])
  kinds=r[:signature].map(&:first)
  raise r[:signature].inspect unless side=="instance" && kinds==(id==1068 ? ["opt"] : ["req"]*types.size)
  next unless (p[:deps]&cut).empty?
  ret=bound.join(" | ")
  p[:result]=ret
  r[:slots].zip(types+[ret]).each do |slot,t|
    k=slot[:index]
    raise k.to_s if a[k].last
    a[k][1]=t
  end
  pars=kinds.zip(types).map { |k,t| (k=="opt" ? "?" : "")+"(#{t})" }
  text << "#{id==295 ? "module" : "class"} #{owner}\n  def #{name}: (#{pars.join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actions.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
