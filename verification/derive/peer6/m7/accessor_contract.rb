require_relative "mint_replay"
require "rbs"
require "open3"
require "fileutils"
prior,evidence,out=ARGV
pairs=JSON.parse(pin("#{evidence}/pairs.json","357aa02506674f4ee202f1cc12158a5b9bb90e0f2a15ed6b42d40556ca9e12a6"))
delta=RBS::Parser.parse_signature(File.read("#{evidence}/delta.rbs")).last
expected,actual=JSON.parse(pin("#{prior}/certificate.json","d588da1365d0dad32d82ed982f4f2e331fa4bb6abc378e425701bd090e667270"))
rows=JSON.parse(pin("#{prior}/decoded.json","abbde00ca8f4591ebbf29f29d168e3b43efc7c38ca3a363ee1663ca14bcf9033"))
raise unless expected==actual && pairs.size==6 && delta.size==6
Dir.mkdir(out)
FileUtils.cp_r("#{prior}/sig",out)
def read_pair(dir,rows,p)
  owner,name=p.values_at("owner","name")
  ["","="].map do |suffix|
    key=[owner,"false",name+suffix]
    row=rows.select{|r|r["key"]==key+["return"]}
    raise unless row.one?
    path=row.first.fetch("path")
    decls=RBS::Parser.parse_signature(File.read("#{dir}/sig/#{path}")).last
    ms=decls.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    hits=ms.select{|m|m.kind==:instance && m.name.to_s==name+suffix}
    raise unless hits.one? && hits.first.overloads.one?
    mt=hits.first.overloads.first.method_type
    raise unless mt.type.return_type.to_s==row.first["type"]
    [JSON.generate([path,*key]),mt]
  end
end
def contract(p,read)
  get,put=read.map{|_,m|m.type}
  raise unless put.required_positionals.one? && get.required_positionals.empty?
  {pair:p,input:put.required_positionals.first.type.to_s,output:put.return_type.to_s,readType:get.return_type.to_s}
end
before=[]
after=[]
pairs.zip(delta).each do |p,decl|
  original=read_pair(prior,rows,p)
  before<<contract(p,original)
  key,mt=original.last
  writer=decl.members.last
  raise unless decl.name.to_s==p["owner"] && writer.name.to_s==p["name"]+"="
  ty=writer.overloads.first.method_type.type.required_positionals.first.type.to_s
  raise unless mt.to_s=="(untyped) ?{ (?) -> untyped } -> #{ty}"
  target=mt.to_s.sub("(untyped)","(#{ty})")
  id=expected.index{|b|b["key"]==key}
  raise unless expected.fetch(id)["branches"]==[mt.to_s]
  path="#{out}/sig/#{JSON.parse(key).first}"
  text=File.read(path)
  loc=mt.location
  raise unless text[loc.start_pos...loc.end_pos]==mt.to_s
  text[loc.start_pos...loc.end_pos]=target
  File.write(path,text)
  expected[id]["branches"]=[target]
end
pairs.each do |p|
  read=read_pair(out,rows,p)
  read.each{|key,m|actual.fetch(actual.index{|b|b["key"]==key})["branches"]=[m.to_s]}
  after<<contract(p,read)
end
raise unless expected==actual
mutants=after.flat_map{|c|[:input,:output,:readType].map{|k|c.merge(k=>c[k]=="::String" ? "::String?" : "::String")}}
file="#{out}/writers.json"
File.write(file,JSON.generate(before+after+mutants))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/AccessorContract.lean",file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[false]*6+[true]*6+[false]*18
File.write("#{out}/certificate.json",JSON.generate([expected,actual]))
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},outside_slots:after,
  withdrawal:"Invalidate both contracts on any write, binding or generator change. Closed app only. See Accessor.Bridge."}))
