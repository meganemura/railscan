require "json"
require "digest"
require "prism"
out=ARGV.fetch(0)
path="app/controllers/stories_controller.rb"
src=File.read("#{out}/#{path}")
pin=Digest::SHA256.hexdigest(src)
raise unless pin=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
files=JSON.parse(File.read("#{out}/predicate.json"))["files"]
selector="update_resubmit_comment_attributes"
target="::StoriesController##{selector}"
entries=files.flat_map{|f|Array(f["calls"]).select{|r|r["method_name"]==selector}.map{|r|[f["path"],r]}}
raise unless entries.size==4
calls=files.find{|f|f["path"]==path}.fetch("calls")
edges=entries.map do |file,c|
  raise unless file==path && c["method_decls"]==[target] && c["kind"]=="typed"
  entry=c.dig("start","line")
  new_line={176=>174,261=>241,274=>272,564=>562}.fetch(entry)
  start=calls.select{|r|r.dig("start","line")==new_line && r["method_name"]=="new"}
  raise unless start.one? && start.first["method_decls"]==["::Story.new"] && start.first["return_type"]=="(::Story & ::Story::_Unsaved)"
  {entry:,origin:start.first,via:c}
end
deps=%w[closed_private_entries no_indirect_writes stable_lookup same_self]+edges.map{|e|e[:entry].to_s}
active=!deps.include?(ENV["HOLD"])
ast=Prism.parse(src)
raise unless ast.success?
sites=[]
ast.value.breadth_first_search do |n|
  if Prism::InstanceVariableReadNode===n && n.name==:@story && [612,613].include?(n.location.start_line)
    sites<<[n.location.start_offset,n.name,"::Story","::Story::_Unsaved"].join("\t")
  end
  false
end
raise unless sites.size==2
File.write("#{out}/helper.tsv",active ? [path,*sites].join("\n")+"\n\n"+src : "")
File.write("#{out}/helper-proof.json",JSON.pretty_generate({pin:,edges:,sites:,deps:,active:,verified:false}))
