require "prism"
require "rbs"
require "digest"
require "fileutils"
require "json"
root,full,index,coverage,prior,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
rows=JSON.parse(File.read(coverage))
raise unless rows.size==286 && rows.map { _1["key"] }.uniq.size==286
mods=facts["models"].to_h { [_1["name"],_1] }
plans=[]
rows.select { _1["after"]=="unknown_return" && _1["call"]=="present?" }.each do |r|
  owner,kind,name=r["key"]
  next unless kind=="instance"
  path=r["file"]
  src=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==facts["inputs"]["files"].fetch(path)
  nodes=[Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  fn=nodes.find { Prism::DefNode===_1 && _1.location.start_line==r["line"] && _1.name.to_s==name }
  next unless fn && fn.body.body.size==1
  col=fn.body.slice[/\A(\w+)\.present\?\z/,1]
  next unless col
  hosts=mods.key?(owner) ? [owner] : ledger["rows"].select { _1["owner"]==owner && _1["name"]==name && _1["hold"].empty? }.map { _1["host"] }
  next if hosts.empty?
  attrs=hosts.map { |h| mods.fetch(h)["attributes"].find { _1["name"]==col } }
  next unless attrs.all? { _1 && _1["reads"]=="::ActiveSupport::TimeWithZone" }
  plans << {key:r["key"],hosts:,attrs:,path:,line:r["line"],ids:["Object#present?",*hosts.map { _1+"#"+col }]}
end
FileUtils.cp_r(prior,out)
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
changes.each do |p|
  file=out+"/"+p[:path].delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  text=File.read(file)
  owner,_,name=p[:key]
  decl=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner }
  methods=decl.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name.to_s==name }
  if methods.empty? && decl.flat_map(&:members).grep(RBS::AST::Members::Include).any? { _1.name.to_s=="::"+owner+"::_Record" }
    methods=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner+"::_Record" }.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  end
  raise unless methods.size==1 && methods.first.overloads.size==1
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]="bool"
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,assumes:["ordinary temporal column reader or nil, standard ActiveSupport present?, stable owners and inclusions"]}))
p changes.map { _1[:key] }
