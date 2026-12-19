require "json"
root=ARGV.fetch(0)
read=->(path){JSON.parse(File.read("#{root}/#{path}.json"))}
rows=->(path){read[path].fetch("delta").filter_map{|_,y|[y.values_at("owner","method","parameter"),y["type"]] if y["type"]}.to_h}
{2213=>[29,33,34,34],2214=>[30,35,36,36],2223=>[33,38,39,39]}.each do |id,sizes|
  rounds=(1..4).map{|n|rows["chain#{id}/#{n}"]}
  raise unless rounds.map(&:size)==sizes && rounds.last==rounds[-2]
  rounds.each_cons(2){|a,b|raise unless (a.keys-b.keys).empty?}
end
base=rows["chain2214/4"]
both=rows["private2218-none"]
raise unless both==rows["chain2223/4"]
a,b,c=%w[scalar_id params_interval stable_dispatch].map{|x|rows["private2218-#{x}"]}
raise unless [a.size,b.size]==[37,38] && a.merge(b)==both && a.select{|k,_|b.key?(k)}==base && c==base
d=read["d2224"]
raise unless d["gains"].size==51 && d.values_at("drift","held","missing","added").all?(&:empty?)
old,now=d.values_at("errors_removed","errors_added").map do |list|
  raise unless list.one? && list.first.last==1
  path,diag=list.first.first
  arg=diag.fetch("call").delete("arguments")
  [path,diag,arg]
end
raise unless old.take(2)==now.take(2) && [old.last,now.last].map{|a|a.fetch(0)["type"]}==["untyped","::Oauth::Client"]
p :ok
