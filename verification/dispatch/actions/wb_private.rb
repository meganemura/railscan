require "json"
require "digest"
require "fileutils"
require "rbs"
require "prism"
root,full,index,prior,out=ARGV
raise if File.exist?(out)
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
entry=ledger["rows"].find { _1["name"]=="sanitize_query_syntax" && _1["single"] }
owner=entry["owner"]
host=entry["host"]
raise unless entry["hold"].empty? && entry.dig("observed","owner")==owner
source=File.read("#{root}/#{entry["source"]}")
sha=Digest::SHA256.hexdigest(source)
# Pinned transfer functions: changing a method body requires reinspection.
raise unless sha=="c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"
order=ledger["orders"].find { _1["host"]==host && _1["single"] }
raise unless order["ok"] && order["chain"].last==owner
file="leaf/searchable/class_methods.rbs"
sig=File.read("#{prior}/#{file}")
names=%w[remove_invalid_search_characters quote_query_tokens]
nodes=[Prism.parse(source).value]
nodes.each { nodes.concat(_1.compact_child_nodes) }
edges=names.map do |name|
  sends=nodes.grep(Prism::CallNode).select { _1.name.to_s==name }
  raise unless sends.size==1 && !sends.first.receiver && sends.first.arguments.slice=="terms"
  row=entry["edges"].find { _1["site"].last==name }
  raise unless row["candidates"]==[owner] && row["hold"]==["owner missing"] && !row["block"]
  raise unless sig.include?("private def #{name}:")
  earlier=order["chain"].take_while { _1!=owner }
  raise if ledger["rows"].any? { _1["host"]==host && earlier.include?(_1["owner"]) && _1["name"]==name }
  row.merge("conditional_owner"=>owner,"negative_lookup"=>earlier,"visibility"=>"private")
end
ids=entry["ids"]+[sha,"String#scrub","to_s contract","private entries closed","class hierarchy","no earlier definition"]
plans=[]
names.each_with_index do |name,i|
  plans << {name:,input:"::String",ids:ids.dup}
  ids << (i.zero? ? "String#gsub" : "String#scan/filter_map/map/join")
  plans << {name:,result:"::String",ids:ids.dup}
end
plans << {name:entry["name"],result:"::String?",ids:ids+["String#presence"]}
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
changes.each do |p|
  match=/^(  (?:private )?def #{p[:name]}: )\(untyped terms\)(.*) -> untyped$/
  if p[:input]
    raise unless sig.sub!(match) { $1+"("+p[:input]+" terms)"+$2+" -> untyped" }
  else
    raise unless sig.sub!(/^(  (?:private )?def #{p[:name]}: .* -> )untyped$/) { $1+p[:result] }
  end
end
RBS::Parser.parse_signature(sig)
FileUtils.cp_r(prior,out)
File.write("#{out}/#{file}",sig)
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],edges:,plans:,changes:,verified:false,rename:false,
  assumptions:["missing runtime owner remains conditional; ordinary class_methods extension and visibility, unchanged ancestor order, no dynamic or external helper entry","standard String conversion, non-overridden String methods and presence; normal exits only"]}))
p changes.size
