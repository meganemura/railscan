# Research-only transformation on one checker's report. A fresh recheck
# remains necessary before trusting a downstream forwarded positional hash.
require "json"
require "prism"
require "sigfactory"
require "digest"
include Sigfactory
targets,root,report,out=ARGV
takers=JSON.parse(File.read(targets)).filter_map do |t|
  next unless t["open"].nil? && t["parameters"].map{|x|x["kind"]}==["req"] && t["name"]!="initialize"
  t["owner"]+"#"+t["name"]
end
def fields(node)
  args=node.arguments&.arguments
  return unless node.receiver.nil? && args&.one? && Prism::KeywordHashNode===args.first
  keys=args.first.elements.map do |item|
    return unless Prism::AssocNode===item && Prism::SymbolNode===item.key
    item.key.unescaped
  end
  return unless keys.any? && keys.uniq==keys && keys.all?{|k|/\A[a-z_]\w*\z/.match?(k)}
  keys.sort
end
ledger=[]
doc=JSON.parse(File.read(report))
doc["files"].each do |file|
  next unless file["kind"]=="ruby"
  path=File.join(root,file.fetch("path"))
  tree=Prism.parse_file(path)
  raise unless tree.success?
  sites={}
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && (keys=fields(n))
      loc=n.location
      key=[n.name.to_s,loc.start_line,loc.start_column,loc.end_line,loc.end_column]
      raise if sites.key?(key)
      sites[key]=keys
    end
    false
  end
  file["calls"].to_a.each do |c|
    next unless c["kind"]=="typed" && c["method_decls"]&.one? && takers.include?(c["method_decls"].first)
    key=[c["method_name"],*%w[start end].flat_map{|l|c.fetch(l).values_at("line","column")}]
    ks=sites[key]
    next unless ks && c["keywords"]&.keys&.sort==ks && c["arguments"]==[] && c["keyword_splats"]==[]
    values=c["keywords"].values
    next unless values.all?{|v|v && Results.arms(v).all?{|a|a=="nil" || /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(a)}}
    record="{ "+ks.map{|k|k+": ("+c["keywords"].fetch(k)+")"}.join(", ")+" }"
    next unless Results.typed(record,"","").first
    ledger<<[file["path"],Digest::SHA256.file(path).hexdigest,key,c["method_decls"],c["keywords"],record]
    c["keywords"]={}
    c["arguments"]=[{"node"=>"hash","type"=>record}]
  end
end
File.write(out,JSON.generate(doc))
File.write(out+".edges",JSON.generate({ledger:,verified:false,rename:false,inputs:[targets,report].map{|p|Digest::SHA256.file(p).hexdigest}}))
p ledger.size
