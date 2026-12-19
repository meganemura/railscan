require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="77d418ce50e8760dc01cf50ffa8acce549614eec79c9c0b2230e13e3e9766bf3"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="e99889ff7544a703a6b01bf3841524894978cb429d9968e3d4a21f0b26fcf356"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
lb,gemfile=cut.shift(2)
files={
 "extras/mastodon.rb"=>"a5f8d5ad4b6499e12279678b91d47d5f9891975ce1dcf4ea8a260aa8df46d421",
 "extras/sponge.rb"=>"54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2",
 "extras/pushover.rb"=>"427c3a35ca38b2e2d87032a1f7c1d7204098dfdd06f7fbfeebadc5a3bc508c0b",
 "config/initializers/telebugs.rb"=>"f9f23ca353c0223d8305ca95547bd20f938781b90fd4e38b6e077e87c096d783"
}
files.each { |path,sha| raise path unless Bridge133.sha(File.join(lb,path))==sha }
raise unless Bridge133.sha(gemfile)=="b097f082e6609c778ca3ac28fa61ce38af998040e042660ff7196fcdcad9f1a4"
laws={
 dispatch:"fixed sources, ordinary completion, no alternate targets",
 sentry:"Sentry.capture_message normal Event or nil, String state from implicit_state",
 push:"ordinary job records and route strings; Sponge success or nil and default Logger true or nil",
 list:"Mastodon.add_list_accounts ends in conditional raise; unused rest args not credited",
 schema:"only declared columns, ordinary casts, JSON terms Array[String], matched_terms Hash[String,Float], no external writes"
}
schema=File.read("#{root}/db/schema.rb")
body=schema.scan(/^  create_table "hotspot_docs".*?^  end/m).fetch(0)
columns=body.scan(/^    t\.(\w+) "(\w+)"/).to_h { |kind,key| [key,kind] }
types=columns.map do |key,kind|
  case kind
  when "integer","bigint" then "::Integer"
  when "boolean" then "bool"
  when "float" then "::Float"
  when "datetime" then "::Time | ::ActiveSupport::TimeWithZone"
  when "json" then {"terms"=>"::Array[::String]","matched_terms"=>"::Hash[::String, ::Float]"}.fetch(key)
  else raise kind
  end
end
sites=Dir.glob("#{root}/app/**/*.rb").sort.flat_map do |path|
  File.readlines(path).each_with_index.filter_map do |line,i|
    [path.delete_prefix(root+"/"),i+1,line.strip] if /\.(pushover!|report_state_mismatch)\(/.match?(line)
  end
end
raise unless sites.size==8
plans=[]
add=lambda do |id,args,dep,tree|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==[id==400 ? "rest" : "req"]*args.size
  plans << {id:id,args:args,deps:[:dispatch,dep],tree:tree,body:r[:body]}
end
add.call(643,[],:schema,leaf.call("::Hash[::String, #{(types.uniq+["nil"]).join(" | ")}]"))
add.call(1082,[s,s],:sentry,leaf.call("::Sentry::Event","nil"))
push={attempt:{body:leaf.call("::Net::HTTPSuccess","nil"),handler:leaf.call("true","nil")}}
add.call(1094,["{ title: ::String, message: ::String | nil, url: ::String, url_title: ::String }"],:push,fork.call(leaf.call("nil"),push))
add.call(400,[nil],:list,leaf.call("nil"))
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
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    next if t.nil?
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  next if p[:args].include?(nil)
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/external.json",JSON.pretty_generate({sites:sites,files:files,columns:columns,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
