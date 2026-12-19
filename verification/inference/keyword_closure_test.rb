require_relative "keyword_closure"

def row(from=[],values=[],blocked=[])
  {from:,values:,blocked:}
end
seed = ["only","::Symbol",1]
g = {a:row([:b],[seed]),b:row([:a]),c:row([:c]),d:row([:b]),e:row([],[seed])}
r = KeywordClosure.solve(g)
raise unless r[:d]==[[seed],[]] && r[:c]==[[],[]]
g[:a][:blocked] << "external"
r = KeywordClosure.solve(g)
raise unless r[:d].last==["external"] && r[:e].last.empty?
raise unless KeywordClosure.solve(g)==r

def check(text)
  node = Prism.parse(text).value.statements.body.first
  call = {"kind"=>"typed","method_decls"=>["::M#use"]}
  loc = ["t.rb",0,node.location.end_offset,"use"]
  KeywordClosure.collect({"t.rb"=>text},"t.rb",{loc=>[call,call]},"::M",{"use"=>"opts"})["use"]
end
raise unless check("use only: %i[a b]")[:values].first[1]=="::Array[::Symbol]"
raise unless check("use only: :show, **external")[:blocked].any?
raise unless check("use only: input")[:blocked].any?
raise unless check("use only: []")[:blocked].any?
