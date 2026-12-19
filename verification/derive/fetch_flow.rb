require_relative "bridge133"
require "open3"
root,lb,prior,out,*cut = ARGV
files = {
  "#{prior}/actual.json"=>"8ab223d54e389815e137c0282f793d7d545da4b43668ecfe72626ab60d9ae731",
  "#{prior}/candidate.rbs"=>"f2ce7c9f481cf86d8dac3b8384d561a4262af49f072555cd1161e39b39c14543",
  "#{lb}/extras/sponge.rb"=>"54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
}
files.each { |f,h| raise f unless Bridge133.sha(f)==h }
rows = Bridge133.inventory(root)
a = JSON.parse(File.read("#{prior}/actual.json"))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
s = "::String"
n = "nil"
opt = [s,n]
http = ["::Net::HTTPSuccess",n]
uri = "::URI::Generic"
count = "::Integer"
obj = "::Hash[::String, ::Object?]"
laws = {
  "dispatch"=>"pinned application methods and compatible calls, ordinary public library contracts",
  "fetch"=>"Sponge fetch or try_fetch success, recursive redirect, nil or exception",
  "json"=>"GitHub contents object with string keys and ordinary JSON values, valid content decodes to String",
  "file"=>"File.write normal return byte count, even if nil input converted to empty string",
  "iana"=>"prior 391/392: nonnil response body split/filter/join",
  "dom"=>"Nokogiri href value String or no endpoint",
  "match"=>"link header string or nil, capture group one string or no match",
  "uri"=>"URI.parse returns Generic subtype, absolute case keeps original String",
  "route"=>"story URL present after guard, ordinary route helper String"
}
raise unless (cut-laws.keys).empty?
spec = {
  382=>[[http],%w[fetch],[]],
  386=>[[[obj],["bool"]],%w[json],[]],
  384=>[[[http.first],opt],%w[json],[386]],
  388=>[[opt,[count]],%w[file],[]],
  381=>[[[count]],[],[382,384,388]],
  394=>[[[s],[count]],%w[file],[]],
  389=>[[[count]],%w[fetch iana],[394]],
  429=>[[[s],opt],%w[dom],[]],
  431=>[[opt,opt],%w[match],[]],
  434=>[[[s],[uri],[s,uri]],%w[uri],[]],
  438=>[[[s],[s],[s,uri],http],%w[fetch route],[]]
}
raise unless [391,392,440].map { a[_1].last }==[http.first,s,http.join(" | ")]
slots = {391=>[http.first],392=>[s],440=>http}
plans = {}
text = File.read("#{prior}/candidate.rbs")
spec.each do |id,(types,deps,parents)|
  r = rows.find { _1[:slots].last[:index]==id }
  owner,side,name = r[:key]
  raise unless side=="instance" && r[:signature].map(&:first)==["req"]*(types.size-1)
  deps = (deps+["dispatch"]+parents.flat_map { plans.fetch(_1)[:deps] }).uniq
  plans[id]={deps:deps,parents:parents,body:r[:body],types:types}
  active = (deps & cut).empty?
  r[:slots].zip(types).each do |slot,t|
    i = slot[:index]
    raise if a[i].last
    slots[i]=t
    a[i][1]=t.join(" | ") if active
  end
  next unless active
  args = types[0...-1].map { "(#{_1.join(" | ")})" }.join(", ")
  text << "class #{owner}\n  def #{name}: (#{args}) -> (#{types.last.join(" | ")})\nend\n"
end
edges = [[382,383,true],[384,387],[388,381],[392,393],[394,389],[429,432,true],
         [431,432,true],[434,437],[438,440]].map { |x,y,g| {src:x,dst:y,guarded:!!g} }
graph = {rows:slots.map { |k,v| {slot:k,types:v} },edges:edges}
Dir.mkdir(out)
rule = "#{__dir__}/FetchFlow.lean"
path = "#{out}/graph.json"
File.write(path,JSON.generate(graph))
log,ok = Open3.capture2e("lean","--run",rule,path)
raise log unless ok.success?
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/jobs.json",JSON.pretty_generate({plans:plans,laws:laws,files:files,cut:cut,log:log,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
