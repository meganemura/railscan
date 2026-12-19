require "json"
require "digest"
require "fileutils"
require "prism"
require "rbs"
root,facts,rails,base,report,out=ARGV
raise unless Digest::SHA256.file(facts).hexdigest=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless Digest::SHA256.file(rails).hexdigest=="850de3c59e39a3e457764c5ced2c3257d9487a4816d1d0c7008b2ba7ee840d84"
ns=JSON.parse(File.read(facts))["namespaces"].to_h{|r|["::"+r["name"],r]}
sites={}
held={}
JSON.parse(File.read(report)).fetch("files").each do |f|
  next unless f["kind"]=="ruby"
  f.fetch("calls").each do |r|
    next unless r["node"]=="block" && r["method_name"]=="included" && r["kind"]=="typed"
    raise unless r["method_decls"].one?
    owner=r["method_decls"].first.delete_suffix(".included")
    unless n=ns[owner]
      held[owner]="namespace not in boot"
      next
    end
    raise owner unless n["extends"].include?("ActiveSupport::Concern") &&
      (n["defined_methods"]+n["generated_methods"]).none?{|m|m["singleton"] && m["name"]=="included"}
    text=File.read(File.join(root,f["path"]))
    node=Prism.parse(text).value.breadth_first_search{|c|Prism::CallNode===c && c.name==:included && [c.location.start_line,c.location.start_column]==r["start"].values_at("line","column")}
    raise unless !node.receiver && !node.arguments && Prism::BlockNode===node.block
    raise if sites.key?(owner)
    sites[owner]={path:f["path"],sha:Digest::SHA256.hexdigest(text),start:r["start"],header:r["end"],
       finish:{"line"=>node.location.end_line,"column"=>node.location.end_column},extends:n["extends"]}
  end
end
raise unless sites.size+held.size==18
Dir.mkdir(out)
Dir[base+"/**/*.rbs"].each do |path|
  text=File.read(path)
  next unless text.include?("def self.included:")
  targets=RBS::Parser.parse_signature(text).last.filter_map do |decl|
    next unless decl.respond_to?(:members) && sites.key?(decl.name.to_s)
    decl.members.filter_map do |m|
      next unless RBS::AST::Members::MethodDefinition===m && m.name==:included && m.kind==:singleton
      [decl.name.to_s,m.location.start_line]
    end
  end.flatten(1)
  next if targets.empty?
  lines=text.lines
  targets.each do |owner,line|
    orig=lines[line-1]
    match=orig.match(/^  def self.included: \(\?untyped base\) \?(\{ .* \}) -> untyped$/) or raise owner
    raise if sites[owner][:input]
    sites[owner][:input]=Digest::SHA256.hexdigest(text)
    next if ENV.fetch("HOLD","").split(",").include?(owner)
    lines[line-1]="  def self.included: () #{match[1]} -> ::Proc?\n                   | "+orig.split("def self.included: ").last
  end
  target=out+"/"+path.delete_prefix(base+"/")
  FileUtils.mkdir_p(File.dirname(target))
  RBS::Parser.parse_signature(lines.join)
  File.write(target,lines.join)
end
raise sites.reject{|_,s|s[:input]}.keys.inspect unless sites.values.all?{|s|s[:input]}
File.write(out+".json",JSON.generate({sites:,held:,requires:["standard Concern singleton lookup","no custom registration overrides",
 "stable module and callback state","block supplied directly"],verified:false,rename:false}))
