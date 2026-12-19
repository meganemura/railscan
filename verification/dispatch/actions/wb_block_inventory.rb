require "json"
require "digest"
require "rbs"
out,*paths=ARGV
raise unless paths.size==4
def blocks(path)
  doc=JSON.parse(File.read(path))
  rows=doc.fetch("files").flat_map do |f|
    next [] unless f["kind"]=="ruby"
    f.fetch("calls").filter_map do |r|
      next unless %w[block itblock].include?(r["node"])
      [[f.fetch("path"),*r.values_at("node","start","method_name")],r.values_at("end","kind","method_decls","return_type")]
    end
  end
  raise unless rows.size==rows.to_h.size
  rows.to_h
end
def category(x,y)
  return "not_typed" unless x[1]=="typed" && y[1]=="typed"
  return "declaration_gap" unless x[2]==y[2] && !x[2].to_a.empty?
  return "result_gap" unless x[3]==y[3]
  return "unknown" if x[3].to_s.match?(/\b(untyped|bot|void)\b/) || x[3].to_s.empty?
  RBS::Parser.parse_type(x[3],require_eof:true)
  "candidate"
rescue RBS::ParsingError
  "non_rbs"
end
a,b,c,d=paths.map{|p|blocks(p)}
raise unless a.size==240 && [b,c,d].all?{|t|a.keys.all?{|k|t.key?(k)} && t.size==a.size}
rows=a.map do |k,x|
  y=b.fetch(k)
  u,v=c.fetch(k),d.fetch(k)
  raise unless x.take(3)==u.take(3) && y.take(3)==v.take(3)
  [k,x,y,category(x,y),category(u,v),u.last,v.last]
end
changes=rows.select{|r|r[3]!=r[4]}
raise unless changes.all?{|r|r[3..4]==%w[unknown candidate]}
common={"link_to"=>5,"class_methods"=>10}
registered=common.merge("setup"=>2,"teardown"=>2,"included"=>17)
raise unless [common.slice("link_to"),common,registered,registered.merge("on_load"=>6,"after_initialize"=>2)].include?(changes.map{|r|r.first.last}.tally)
counts=[3,4].map{|i|rows.map{|r|r[i]}.tally}
File.write(out,JSON.generate({counts:,rows:,inputs:paths.map{|p|Digest::SHA256.file(p).hexdigest},
  scope:"outer declaration and result only; nested dispatch not certified",verified:false,rename:false}))
p counts
