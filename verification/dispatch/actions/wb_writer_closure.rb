require "digest"
require "json"
require "rbs"
require "fileutils"
full,base,prior,out=ARGV
raise if File.exist?(out)
raw=File.read(full+"/facts.json")
raise unless Digest::SHA256.hexdigest(raw)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
facts=JSON.parse(raw)
e=JSON.parse(File.read(prior+".family.json"))
raise unless e.fetch("hold").empty?
e.fetch("pins").each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
def image(dir)
  Dir.chdir(dir){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
end
raise unless image(prior)==e.fetch("sha")
hold=ENV.fetch("HOLD","").split(",")
rows={}
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
facts.fetch("models").each do |model|
  name=model.fetch("name")
  file=name.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rbs"
  dest=out+"/"+file
  src=File.read(File.exist?(dest) ? dest : base+"/"+file)
  decls=RBS::Parser.parse_signature(src).last
  matches=decls.flat_map do |d|
    next [] unless d.respond_to?(:members) && ["::"+name,"::"+name+"::_Record"].include?(d.name.to_s)
    d.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance && m.name==:update!}
  end
  raise name unless matches.one?
  method=matches.first
  deps=[name+"#update!","transaction","lookup","save!"]
  result=hold.intersect?(deps) ? "untyped" : "true?"
  before=method.overloads.map{|o|o.method_type.type.return_type.to_s}
  raise name unless (before-%w[true true?]).empty? && !before.empty?
  text=method.location.source
  replacement=text.gsub(/ -> true\??(?=\s*(?:\||\z))/," -> "+result)
  raise name unless src.sub!(text,replacement)
  targets=e.fetch("rows").select{|r|r["id"].start_with?(name+"#")}
  targets.each do |r|
    key=r["id"].split("#").last
    pattern="  def #{key}: () ?{ (?) -> untyped } -> true?"
    raise key unless src.sub!(pattern,pattern.delete_suffix("true?")+result)
  end
  after=RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance && m.name==:update!}
  end
  raise name unless after.one? && after.first.overloads.map{|o|o.method_type.type.return_type.to_s}==[result]*before.size
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,src)
  rows[name]={before:before,result:result,deps:deps,dependent:targets.map{|r|r["id"]}}
end
raise unless (hold-rows.values.flat_map{|r|r[:deps]}).empty?
File.write(out+".writers.json",JSON.pretty_generate({rows:rows,sha:image(out),prior:e["sha"],hold:hold,
  assumes:e["assumes"],scope:"instance writers only; no persistence postcondition",verified:false,rename:false}))
p [image(out),rows.values.flat_map{|r|r[:before]}.tally,rows.values.map{|r|r[:result]}.tally]
