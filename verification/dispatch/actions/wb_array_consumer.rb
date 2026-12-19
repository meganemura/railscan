require "json"
require "prism"
require "digest"
require "tmpdir"
root,left,right,ledger,rbs,out=ARGV
e=JSON.parse(File.read(ledger))
# Replay without trusting the input bounds or caller-supplied spans.
Dir.mktmpdir do |dir|
  replay=File.join(dir,"facts")
  raise unless system({"HOLD"=>""},RbConfig.ruby,File.join(__dir__,"wb_array_evidence.rb"),root,left,right,replay,out:File::NULL)
  raise "stale or altered ledger" unless e==JSON.parse(File.read(replay))
end
src=File.read(rbs+"/embed_provider.rbs")
signature=src.lines.find{|l|l.include?("def self.normalize_config:")}
raise unless signature && signature.include?("-> { name: ::String, hosts: ::Array[::String], path_prefix: ::String, attributes: ::Array[::String]? }?")
facts=e["facts"].to_h{|f|[f["span"][0]["line"].to_s,f]}
hold=ENV.fetch("HOLD","").split(",")
tree=Prism.parse_file(File.join(root,e.fetch("path")))
raise unless tree.success?
rows=[]
tree.value.breadth_first_search do |node|
  next false unless Prism::CallNode===node && Prism::CallNode===node.receiver && node.receiver.name==:Array
  loc=node.receiver.location
  key=loc.start_line.to_s
  next false unless facts.key?(key)
  span=[{"line"=>loc.start_line,"column"=>loc.start_column},{"line"=>loc.end_line,"column"=>loc.end_column},"Array"]
  raise unless facts.fetch(key)["span"]==span
  map=key!="171"
  raise unless node.name==(map ? :map : :filter_map)
  deps=map ? ["171",key] : [key]
  missing=deps.flat_map{|d|f=facts.fetch(d); f["bound"] ? f["deps"] & hold : [d]}.uniq
  missing<<"iteration" if hold.include?("iteration")
  exit_deps=missing+(hold & (map ? ["string"] : ["record"]))
  rows<<{key:key,source:span,consumer:node.name,owner:map ? "::Array#map" : "::Enumerable#filter_map",
    depends:deps,missing:missing,exit_missing:exit_deps,
    yield_type:missing.empty? ? "::document_value" : nil,
    normal_result:exit_deps.empty? ? (map ? "::Array[::String]" : "::Array[{ name: ::String, hosts: ::Array[::String], path_prefix: ::String, attributes: ::Array[::String]? }]") : nil}
  false
end
raise unless rows.map{|r|r[:key]}.sort==%w[171 177 191]
File.write(out,JSON.pretty_generate({ledger:Digest::SHA256.file(ledger).hexdigest,signature:signature.strip,rows:rows,
 assumes:"standard decoded trees, unchanged blocks, no mutation, standard Array iteration and String conversions; record result from existing signature",
 verified:false,rename:false}))
p rows.map{|r|[r[:key],!!r[:yield_type],!!r[:normal_result]]}.sort
