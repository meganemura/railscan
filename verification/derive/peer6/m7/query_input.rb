require_relative "mint_replay"
require_relative "overlay"
require "fileutils"
require "open3"
app,prior,out=ARGV
pins={"controllers/books/searches_controller.rb"=>"9109a898a95ddef7c24ab2753b599fa30af6b3d93a198f2bb69ce30be9c90b0b",
      "controllers/searches_controller.rb"=>"3aa44c3936c5822a911baaf78b9f22f4ef83abd163f792610b14ca54e1e63980",
      "models/leaf/searchable.rb"=>"c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"}
pins.each{|f,h|pin("#{app}/app/#{f}",h)}
sites=[]
Dir.glob("#{app}/{app,lib}/**/*.rb").sort.each do |f|
  parse=Prism.parse_file(f)
  raise f unless parse.success?
  queue=[parse.value]
  until queue.empty?
    node=queue.pop
    queue.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::CallNode) && node.name==:search
    sites<<[f.delete_prefix("#{app}/app/"),node.location.start_line,node.arguments&.slice]
  end
end
raise sites.inspect unless sites.sort==[[pins.keys[0],8,"params[:q]"],[pins.keys[0],16,"params[:search]"],[pins.keys[1],9,"params[:q]"]]
rows=pin("#{prior}/decoded.json","16cb19e6dc47b9f18ff2ca68c9b67b94ddc1da98ea9ed04d3d1cb90f8cb76385")
cert=pin("#{prior}/certificate.json","737627f67ffab8590d10b4602d3b0111fccb0cbba7fb719125bac41ce455eb67")
Dir.mkdir(out)
premises={1006=>"q missing or scalar string",1007=>"search missing or scalar string"}
# Conservative invalidation of conditional call contracts, not logical necessity.
edges={1006=>[],1007=>[],403=>[1006,1007],847=>[1007],386=>[847],
       401=>[403,386],400=>[401],405=>[400],402=>[405],195=>[402],
       385=>[405,386],848=>[385,847]}
graph=edges.map{|i,deps|{head:i,needs:deps,current:true}}
cases=[[],[1006],[1007],[1006,1007]].map do |drop|
  kept=[]
  edges.each{|i,deps|kept<<i if !drop.include?(i) && (deps-kept).empty?}
  {dropIds:drop,kept:kept}
end
path="#{out}/cuts.json"
File.write(path,JSON.generate([graph,cases+cases.drop(1).map{|c|c.merge(kept:edges.keys)}]))
log,ok=Open3.capture2e("lean",File.join(__dir__,"QueryInput.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),path)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*4+[false]*3
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,sites:sites,premises:premises,
  assumptions:"prior ledger, fixed dispatch, no dynamic callers, same app snapshot; cuts scoped to listed edges"}))
cases.each_with_index do |c,j|
  gone=edges.keys-c[:kept]-premises.keys-[403]
  delta=gone.to_h{|i|[i,["untyped"]]}
  delta[403]=["::String?"] if c[:kept].include?(403)
  dir="#{out}/arm#{j}"
  Dir.mkdir(dir)
  e,d=JSON.parse(cert)
  a=JSON.parse(rows)
  apply_overlay(prior,dir,a,e,d,delta,withdraw:gone)
  p [j,gone,a.count{|r|!r["type"].include?("untyped")}]
end
