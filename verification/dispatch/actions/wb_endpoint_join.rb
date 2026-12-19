require "prism"

require_relative "wb_endpoint_guard"
root,out,*paths=ARGV
EndpointGuard.sites(root)
AST=Prism.parse_file(File.join(root,EndpointGuard::FILE)).value
def point(loc,side)
  {"line"=>loc.public_send("#{side}_line"),"column"=>loc.public_send("#{side}_column")}
end
raise unless paths.size==6
def extract(path)
  file=JSON.parse(File.read(path)).fetch("files").select{|f|f["path"]==EndpointGuard::FILE}
  raise unless file.one? && file.first["status"]=="typed"
  calls=file.first.fetch("calls").select{|r|(110..121).cover?(r.dig("start","line"))}
  %w[http start request_get read_body].to_h do |name|
    matches=calls.select{|r|r["method_name"]==name}
    raise unless matches.one?
    c=matches.first
    node=AST.breadth_first_search{|n|Prism::CallNode===n && n.name.to_s==name && point(n.location,:start)==c["start"]}
    full=point(node.location,:end)
    head=point(node.closing_loc || node.message_loc,:end)
    raise name unless [full,head].include?(c["end"])
    c=c.merge("end"=>head,"full_end"=>full)
    raise unless c["kind"]=="typed" && !c["method_decls"].to_a.empty?
    [name,c.slice("full_end","start","end","method_decls","return_type")]
  end
end
mixed,live,fake=paths.each_slice(2).map do |a,b|
  rows=extract(a)
  raise unless rows==extract(b)
  rows
end
raise unless live["http"]["return_type"]=="singleton(::Net::HTTP)" &&
             fake["http"]["return_type"]=="::ClientMetadataDocumentTestHelper::FakeHttp"
rows=mixed.map do |method,r|
  variants=[live.fetch(method),fake.fetch(method)]
  raise unless variants.all?{|v|v.values_at("start","end")==r.values_at("start","end")}
  owners=variants.flat_map{|v|v.fetch("method_decls")}.uniq
  types=variants.map{|v|v.fetch("return_type")}.uniq
  raise if types.any?{|t|t.match?(/\b(untyped|void|bot)\b/)}
  {method:,mixed:r,paths:variants,missing:owners-r.fetch("method_decls"),
   conditional_return:types.join(" | ")}
end
raise unless rows.map{|r|r[:missing].size}==[0,0,1,1]
File.write(out,JSON.pretty_generate({file:EndpointGuard::FILE,sha:EndpointGuard::SHA,
  branches:["standard Net::HTTP","standard fixture"],rows:,pins:paths.map{|p|Digest::SHA256.file(p).hexdigest},
  requires:["closed shared accessor writes per wb_storage_join","stable normal HTTPS parse, present host and integer port",
  "ordinary block forwarding and response contracts","same connection origin across nested yields"],
  invalidate:"unknown third receiver or missing branch retracts joined result",verified:false,rename:false}))
