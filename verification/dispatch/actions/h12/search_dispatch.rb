require "json"
require "prism"
require "digest"
root,report=ARGV
file="app/controllers/search_controller.rb"
src=File.read("#{root}/#{file}")
pins={file=>"c88bc4d3499fd321ecfc5b01206e0a44c4c7f7fca93ea3f01fef54990f6a8ebc","app/models/search.rb"=>"e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"}
pins.each{|path,h|raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest==h}
files=JSON.parse(File.read(report))["files"].select{|f|f["path"]==file}
raise unless files.one?
calls=files.first.fetch("calls")
nodes=[]
Prism.parse(src).value.breadth_first_search do |n|
  nodes<<n if Prism::CallNode===n && %i[new search_params permit params].include?(n.name)
  false
end
rows=[[8,21,:new],[8,25,:search_params],[36,21,:new],[42,11,:permit],[42,4,:params]].map do |line,col,name|
  found=nodes.select{|n|n.name==name && n.message_loc.start_line==line && n.message_loc.start_column==col}
  raise unless found.one?
  loc=found.first.location
  hits=calls.select{|c|c["method_name"]==name.to_s && c["start"]=={"line"=>loc.start_line,"column"=>loc.start_column} && c["end"]=={"line"=>loc.end_line,"column"=>loc.end_column}}
  raise unless hits.one?
  {line:,col:,name:,expr:loc.slice,static:hits.first.slice("kind","receiver_type","return_type","method_decls"),same_boot:false,complete:false,reason:"receiver class and method lookup at this boot are not certified"}
end
puts JSON.pretty_generate({pins:,report_hash:Digest::SHA256.file(report).hexdigest,rows:})
