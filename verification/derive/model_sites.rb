require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="305bb9a8c0bdc2fb3eac755c9a6b1e07b77aad1273be3516e09a6485a508d3c8"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="28e54f9f1e0d0523e08ff8eed87b658663d5c30535df127bca767a3bd1ad236b"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned ordinary calls, no implicit nonlocal returns",
 callbacks:"only these three model callbacks call ModActivity.create_for!, create! single hash",
 validation:"ActiveModel errors.add returns Error",
 text:"integer truncation and HtmlEncoder.decode String to String",
 counters:"false keyword preserved through Vote.on, ordinary conditional completion",
 tags:"tag arrays, join String, Hash literal with homogeneous String array values",
 otp:"ROTP 6.4 verify returns timestamp Integer or nil, ordinary scalar param"
}
sites=Dir.glob("#{root}/app/**/*.rb").sort.flat_map do |file|
  File.readlines(file).each_with_index.filter_map do |line,i|
    next unless line.include?("ModActivity.create_for!")
    raise unless line.include?("ModActivity.create_for! self")
    [file.delete_prefix(root+"/"),i+1,Prism.parse_file(file).value.statements.body.grep(Prism::ClassNode).fetch(0).constant_path.slice]
  end
end
owners=sites.map(&:last).sort
raise unless owners==%w[ModMail ModNote Moderation]
plans=[]
add=lambda do |id,args,law,t|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==[(id==907 ? "opt" : "req")]*args.length
  plans << {id:id,args:args,deps:[:dispatch,law],tree:t,body:r[:body]}
end
add.call(723,[owners.map { "::"+_1 }.join(" | ")],:callbacks,leaf.call("::ModActivity"))
add.call(786,[],:validation,fork.call(leaf.call("::ActiveModel::Error"),leaf.call("nil")))
add.call(907,["::Integer"],:text,leaf.call(s))
vote=rows.find { _1[:key]==["::Vote","singleton","on"] }
tail=vote[:node].body.body.last
raise unless Prism::IfNode===tail && tail.predicate.slice=="update_counters" && !tail.subsequent
raise unless defs.fetch(939)[:node].body.body.last.arguments.arguments.last.elements.any? { _1.key.slice=="update_counters:" && Prism::FalseNode===_1.value }
raise unless vote[:node].slice.lines.grep(/\breturn\b/).one? && vote[:node].slice.include?("return if !v.new_record?")
add.call(939,[],:counters,leaf.call("nil"))
plans.last[:callee]=vote[:body]
add.call(942,[],:tags,leaf.call("::Hash[::String, ::Array[::String]]"))
add.call(1043,["::String | nil"],:otp,leaf.call("::Integer","nil"))
Dir.mkdir(out)
file="#{out}/trees.json"
File.write(file,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps].map(&:to_s)&cut).empty?
  r=defs.fetch(p[:id])
  owner,side,name=r[:key]
  ret=ts.join(" | ")
  p[:result]=ret
  if p[:id]==786
    p[:held]="protected not representable in this RBS visibility model"
    next
  end
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  p[:args]=["?::Integer"] if p[:id]==907
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/model.json",JSON.pretty_generate({sites:sites,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
