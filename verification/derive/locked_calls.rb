require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="c263da39be44c133e573da6f1a37f704a085fb5a9124fa7e158febb100209698"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="90093e171835a8af68bd841a393cec3211d177273878e231b961751f6461a080"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
lock,dir=cut.shift(2)
raise unless Bridge133.sha(lock)=="ada271e42a3f578e26c4efcb009f0a6f2ce2d4f5a0b2839739d30840a38b6ba8"
init=File.join(File.dirname(lock),"config/initializers/telebugs.rb")
raise unless Bridge133.sha(init)=="f9f23ca353c0223d8305ca95547bd20f938781b90fd4e38b6e077e87c096d783"
versions={"nokogiri"=>"1.19.7-x86_64-linux-gnu","sentry-ruby"=>"7.3.0","rack-mini-profiler"=>"5.0.0","actionpack-page_caching"=>"1.2.5"}
hashes=versions.map do |name,v|
  digest=Bridge133.sha("#{dir}/#{name}-#{v}.gem")
  raise unless File.readlines(lock,chomp:true).include?("  #{name} (#{v}) sha256=#{digest}")
  [name,v,digest]
end
laws={
 dispatch:"ordinary pinned controller and model calls without hidden control transfer",
 html:"HTML4 Document, at_css node and href attribute on successful path, text String",
 profiler:"authorize_request stores true",
 sentry:"Telebugs.user delegates to Sentry.set_user, nil when inactive, Scope returns argument hash; scalar strings or nil",
 cookies:"ordinary incoming string cookie jar without foreign writes, each returns backing hash",
 pages:"pinned six call sites; enabled after_action returns callback list containing block, disabled nil"
}
sites=Dir.glob("#{root}/app/controllers/**/*.rb").sort.flat_map do |path|
  File.readlines(path).grep(/^\s*caches_page /).map(&:strip)
end
raise unless sites.size==6 && sites.all? { /\Acaches_page :\w+(, :\w+)*(, if: -> \{ params\[:ip\].blank\? \})?\z/.match?(_1) }
plans=[]
add=lambda do |id,args,law,t|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==(args.empty? ? [] : [id==5 ? "rest" : "req"])
  plans << {id:id,args:args,deps:[:dispatch,law],tree:t,body:r[:body]}
end
add.call(5,["::Symbol | { if: ^() -> bool }"],:pages,leaf.call("::Array[::Proc]","nil"))
add.call(8,[],:cookies,leaf.call("::Hash[::String, ::String | nil]"))
add.call(12,[],:profiler,leaf.call("true","nil"))
[11,13].each do |id|
  raise unless defs.fetch(id)[:node].slice.include?("Telebugs.user ")
  add.call(id,[],:sentry,leaf.call("::Hash[::Symbol, ::String | nil]","nil"))
end
raise unless defs.fetch(967)[:node].slice.include?("parsed = Nokogiri::HTML(converted.to_s)")
n=defs.fetch(973)[:node].body.body.last
%i[text [] attributes at_css].each do |op|
  raise unless n.name==op && !n.safe_navigation?
  n=n.receiver
end
raise unless n.slice=="parsed"
add.call(973,["::Nokogiri::HTML4::Document"],:html,leaf.call(s))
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
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  p[:args]=["*(#{p[:args].first})"] if p[:id]==5
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/locked.json",JSON.pretty_generate({sites:sites,hashes:hashes,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
