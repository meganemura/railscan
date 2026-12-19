require "prism"
require "digest"
require "json"
require "rbs"
root,rails,input,b1,b2,out=ARGV
pins={input=>"2745e07dff5c20405d568348c57bc290e5b718b93ea20f86264db453dfbf969c",
 rails+"/navigation_helper.rb"=>"839a4a9d7c76671c016019d34c22187c15cc78728bf4b651a896750985e9ce89",
 rails+"/tag_helper.rb"=>"55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb"}
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
owner="::ActionView::Helpers::NavigationHelper#link_to"
reports=[b1,b2].map do |p|
  JSON.parse(File.read(p)).fetch("files").flat_map do |f|
    next [] unless f["kind"]=="ruby"
    f.fetch("calls").filter_map do |r|
      next unless r["method_decls"].to_a.include?(owner)
      raise unless r["method_decls"]==[owner] && r["kind"]=="typed" && r["return_type"]=="untyped"
      [f.fetch("path"),r.fetch("start"),r.fetch("end")]
    end
  end
end
def point(loc,key)
  {"line"=>loc.public_send("#{key}_line"),"column"=>loc.public_send("#{key}_column")}
end
sites=reports.first.map do |path,start,head|
  src=File.read(File.join(root,path))
  tree=Prism.parse(src)
  raise unless tree.success?
  call=tree.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:link_to && point(n.location,:start)==start}
  raise unless Prism::BlockNode===call.block && !call.receiver
  raise unless point(call.closing_loc || call.arguments.location,:end)==head
  finish=point(call.location,:end)
  raise unless reports.last.count([path,start,finish])==1
  escape=call.block.breadth_first_search{|n|Prism::BreakNode===n || Prism::ReturnNode===n || Prism::YieldNode===n}
  raise if escape
  [path,Digest::SHA256.hexdigest(src),start,head,finish]
end
raise unless sites.size==5 && reports.last.size==sites.size
src=File.read(input)
deps=%w[lookup capture tag_builder html_safe ordinary_control]
unless deps.intersect?(ENV.fetch("HOLD","").split(","))
  raise unless src.sub!(/(def link_to: .* -> )untyped$/){$1+"::String"}
end
RBS::Parser.parse_signature(src)
File.write(out,src)
File.write(out+".json",JSON.generate({sites:,pins:,deps:,scope:"listed sites only, no forwarded escape or override",verified:false,rename:false}))
