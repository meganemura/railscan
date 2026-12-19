require "prism"
require "json"
require "digest"
root,left,right,out=ARGV
file="app/models/embed_provider.rb"
path=File.join(root,file)
sha=Digest::SHA256.file(path).hexdigest
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
tables=[left,right].map do |report|
  rows=JSON.parse(File.read(report)).fetch("files").select{|f|f["path"]==file && f["kind"]=="ruby"}
  raise unless rows.one? && rows.first["status"]=="typed"
  rows.first.fetch("calls").group_by{|c|c.values_at("start","end","method_name")}
end
hold=ENV.fetch("HOLD","").split(",")
facts=[]
tree=Prism.parse_file(path)
raise unless tree.success?
tree.value.breadth_first_search do |n|
  if Prism::CallNode===n && n.name==:Array && [171,177,191].include?(n.location.start_line)
    loc=n.location
    span=[{"line"=>loc.start_line,"column"=>loc.start_column},{"line"=>loc.end_line,"column"=>loc.end_column},"Array"]
    owner="::Kernel#Array"
    deps=%w[decoder closed kernel mutation]+[loc.start_line.to_s]
    unless tables.all?{|t|rows=t.fetch(span,[]);rows.one? && rows.first["kind"]=="typed" && rows.first["method_decls"]==[owner]}
      deps<<"unresolved"
    end
    missing=deps.intersection(hold+["unresolved"])
    facts<<{span:span,required_owner:owner,deps:deps,missing:missing,
      bound:missing.empty? ? "::Array[::document_value]" : nil}
  end
  false
end
raise unless facts.size==3
File.write(out,JSON.pretty_generate({path:file,sha:sha,reports:[left,right].map{|r|Digest::SHA256.file(r).hexdigest},
 rules:{nil:[],array:"same array",hash:"array of [String, document_value]",scalar:"singleton array"},
 requires:"closed standard decoded inputs, no extended conversions, no mutation or dispatch changes",
 facts:facts,verified:false,rename:false}))
p facts.count{|f|f[:bound]}
