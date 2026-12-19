require_relative "../../bridge133"
require "rbs"
out,ledger=ARGV
raise unless Bridge133.sha(ledger)=="05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"
a=JSON.parse(File.read(ledger))
plans=JSON.parse(File.read("#{out}/plans.json"))
raise unless plans.map{|x|x["index"]}==[400,427,444]
expected=plans.to_h do |p|
  key,ty=a.fetch(p.fetch("index"))
  (owner,side,name),_,sha,_,offset=JSON.parse(key)
  raise unless side=="instance" && name=="perform" && sha==p["source"] && owner==p["owner"] && offset==1
  [owner,ty]
end
rules=%w[raise mastodonAdd systemExceptionTrue withShard checkpoint sqlitePragma]
cuts=[[],*rules.map{|x|[x]},rules]
cuts.each_with_index do |cut,i|
  file="#{out}/trial#{i}.rbs"
  raise unless system("lean","--run",File.join(__dir__,"JobExit.lean"),"#{out}/plans.json",file,*cut)
  decls=RBS::Parser.parse_signature(File.read(file)).last
  actual=decls.to_h do |d|
    raise unless d.members.one? && RBS::AST::Declarations::Class===d
    m=d.members.first
    raise unless m.name==:perform && m.kind==:instance && m.overloads.one?
    mt=m.overloads.first.method_type
    t=mt.type.return_type.to_s
    raise unless mt.to_s=="[A] (*A) -> #{t}" || mt.to_s=="[A] (*A) -> (#{t})"
    [d.name.to_s,t]
  end
  remove=cut.map{|k|[0,0,1,2,2,2].fetch(rules.index(k))}.uniq.map{|n|expected.keys.fetch(n)}
  raise [actual,expected].inspect unless actual.size==decls.size && actual==expected.except(*remove)
  p [cut,actual.keys]
end
