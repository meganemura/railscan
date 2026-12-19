require_relative "mint_replay"
require "open3"
dir,app,prior,out=ARGV
require File.expand_path("inventory",dir)
rows=JSON.parse(pin("#{prior}/decoded.json","24bc4fb89fb8d4668715c440a046adb8f83dc950f942f9f938e1e7ff2c25d2a1"))
keys=rows.select{|r|r["decoded"]=="nil" && r["key"].last=="return"}.to_h{|r|[r["key"].take(3),r["line"]]}
raise unless keys.size==23
def inspect_body(d)
  reads=[]
  writes=[]
  fields=[]
  Inventory.nodes(d.body) do |n|
    fields<<n.name if Prism::InstanceVariableReadNode===n
    reads<<[n.name,n.location.start_line] if Prism::LocalVariableReadNode===n
    writes<<[n.name,n.location.start_line,n.value.slice,n.depth] if Prism::LocalVariableWriteNode===n
  end
  hazard=writes.select{|a|a[2]=="nil" && writes.any?{|b|b[0]==a[0] && b[2]!="nil"}}
  {reads:reads,writes:writes,fields:fields,hazard:hazard}
end
audit={}
Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.each do |path|
  tree=Prism.parse_file(path)
  raise path unless tree.success?
  Inventory.walk(tree.value) do |d,o,s|
    line=keys[["::"+o,s.to_s,d.name.to_s]]
    next unless line
    raise if audit.key?(line)
    audit[line]=inspect_body(d).merge(source:Digest::SHA256.file(path).hexdigest)
  end
end
raise (keys.values-audit.keys).inspect unless audit.size==keys.size
p [audit.size,audit.select{|_,r|r[:hazard].any?}.keys,audit.select{|_,r|r[:fields].any?}.keys]
gem "rack","3.2.9"
require "rack/multipart/parser"
path,line=Rack::Multipart::Parser.method(:parse_boundary).source_location
src=pin(path,"db79a42e9eb2f8bc18b2578ea5c1562f6aaff6fd31caec333c9add5f3326a696")
defs=[]
Inventory.walk(Prism.parse(src).value){|n,*|defs<<n if n.location.start_line==line}
raise unless defs.one?
result=inspect_body(defs.first)
raise unless result[:writes].select{|r|r.first==:boundary}==[[:boundary,140,"nil",0],[:boundary,191,"value",1]]
raise unless defs.first.body.body.last.slice=="boundary"
samples=["text/plain","multipart/form-data; boundary=abc",'multipart/form-data; boundary="example"']
raise unless samples.map{|s|Rack::Multipart::Parser.parse_boundary(s)}==[nil,"abc","example"]
log,ok=Open3.capture2e("lean",File.join(__dir__,"Rebind.lean"))
puts log
raise unless ok.success? && !log.include?("sorryAx")
Dir.mkdir(out)
File.write("#{out}/audit.json",JSON.pretty_generate({app:audit,rack:result,assumptions:["no untracked writes, default StringScanner scan or matched capture retains String on normal assignment, raise exits, no alternate return"]}))
File.write("#{out}/conditional.rbs","class ::Rack::Multipart::Parser\n  def self.parse_boundary: (::String?) -> ::String?\nend\n")
m=RBS::Parser.parse_signature(File.read("#{out}/conditional.rbs")).last.first.members.first
raise unless m.kind==:singleton && m.name==:parse_boundary && m.overloads.first.method_type.to_s=="(::String?) -> ::String?"
