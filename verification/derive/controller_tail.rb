require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="b75740577a99a4c3f15dac2254203e016768ccfb4d608738aa3207803fb928a7"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="6e26f3c9f740038565ffe95821f2aabc54eea43dc956ffd6b7322b9bfac4a5d7"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
i="::Integer"
s="::String"
rel="::ActiveRecord::Relation"
ar="::Array[::String]"
params="::ActionController::Parameters"
terms=[ar,"nil"]
laws={
 "relation"=>"standard active record scopes including query input, create receivers and association preloads",
 "counter"=>"ordinary non-grouped update_counters and touch_all return affected count",
 "terms"=>"persisted hotspot term String, no additional pluck columns, apply_current_vote forwards",
 "permit"=>"story_params and except preserve Parameters",
 "request"=>"ordinary scalar params, String#to_i, session and moderator callback routes",
 "assignment"=>"assignment returns RHS, ordinary attribute readers and existing memo array",
 "dispatch"=>"pinned bodies and normal Rails calls with stable targets, no implicit nonlocal exits",
 "strings"=>"ordinary comparisons, matching, concatenation and assigned text",
 "api"=>"normal update_column Boolean, destroy! returns receiver"
}
raise unless (cut-laws.keys).empty?
methods={
  all:["relation",rel],order:["relation",rel],where:["relation",rel],preload:["relation",rel],
  touch_all:["counter",i],update_counters:["counter",i],
  redirect_to:["request",i],github_disconnect:["request",i],mastodon_disconnect:["request",i],
  apply_current_vote:["terms",*terms],pluck:["terms",ar],
  story_params:["permit",params],except:["permit",params],
  email:["assignment",s,"nil"],title:["assignment",s,"nil"],username:["assignment",s,"nil"],
  category:["assignment",s,"nil"],find_by:["relation","::Hat","nil"],
  destroy!:["api","::Message"],update_column:["api","bool"],:<< =>["strings",s],
  :> =>["strings","bool"],:>= =>["strings","bool"]
}
ids=[6,91,134,135,136,141,142,144,146,148,150,151,152,153,166,171,202,205,210,226,241,242,247,257,267,715,716,924,974,998,1001,1060,1085]
plans=ids.map do |id|
  r=defs.fetch(id)
  deps=["dispatch"]
  deps << "relation" if [148,151,152,242].include?(id)
  deps << "request" if [247,267,153].include?(id)
  leaf=->(*ts) { {leaf:{types:ts}} }
  fork=->(l,h) { {fork:{left:l,right:h}} }
  evidence=[]
  tree=lambda do |n|
    case n
    when nil then leaf.call("nil")
    when Prism::StatementsNode then tree.call(n.body.last)
    when Prism::IfNode then fork.call(tree.call(n.statements),tree.call(n.subsequent))
    when Prism::ElseNode then tree.call(n.statements)
    when Prism::InstanceVariableWriteNode
      if id==153
        raise unless n.name==:@kinds && n.value.slice.include?("KINDS & Array")
        next leaf.call(ar)
      end
      {put:{rhs:tree.call(n.value)}}
    when Prism::InstanceVariableOrWriteNode
      raise unless id==144 && n.value.elements.all? { Prism::StringNode===_1 }
      deps << "assignment"
      {memo:{old:leaf.call(ar),rhs:leaf.call(ar)}}
    when Prism::OrNode
      raise unless id==6 && n.left.name==:== && n.right.name==:match
      deps << "strings"
      fork.call(leaf.call("true"),leaf.call("::MatchData","nil"))
    when Prism::StringNode then leaf.call(s)
    when Prism::TrueNode then leaf.call("true")
    when Prism::LocalVariableReadNode
      raise unless n.name==:p && [247,267].include?(id)
      leaf.call(i)
    when Prism::CallNode
      if n.attribute_write?
        deps << "assignment"
        next({put:{rhs:tree.call(n.arguments.arguments.last)}})
      elsif n.name==:new
        raise unless %w[InvitationRequest ModMail].include?(n.receiver.slice)
        deps << "relation"
        next leaf.call("::"+n.receiver.slice)
      elsif n.name==:[] && id==226 && n.slice=="params[:title]"
        deps << "request"
        next leaf.call(s,"nil")
      end
      law,*ts=methods.fetch(n.name)
      raise if n.safe_navigation? && !ts.include?("nil")
      deps << law
      evidence << [n.location.start_offset,n.slice,law]
      leaf.call(*ts)
    else raise [id,n.slice].inspect
    end
  end
  scan=lambda do |n|
    raise if %i[def_node lambda_node ensure_node rescue_node].include?(n.type)
    if Prism::ReturnNode===n
      raise if n.arguments && !n.arguments.arguments.one?
      [tree.call(n.arguments&.arguments&.first)]
    else
      n.compact_child_nodes.flat_map { scan.call(_1) }
    end
  end
  body=r[:node].body
  t=scan.call(body).reduce(tree.call(body)) { |rest,x| fork.call(x,rest) }
  {id:id,tree:t,sites:evidence,deps:deps.uniq,body:r[:body]}
end
Dir.mkdir(out)
file="#{out}/trees.json"
File.write(file,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size && bounds[ids.index(148)]==bounds[ids.index(151)]
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps]&cut).empty?
  id=p[:id]
  r=defs.fetch(id)
  owner,side,name=r[:key]
  args=id==146 ? [rel] : []
  raise unless side=="instance" && r[:signature].map(&:first)==["req"]*args.size
  ret=ts.join(" | ")
  p[:result]=ret
  r[:slots].zip(args+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "class #{owner}\n  def #{name}: (#{args.join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/tail.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
