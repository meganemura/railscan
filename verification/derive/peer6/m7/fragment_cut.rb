require_relative "forward_catalog"
ctx,out=ARGV
sites=JSON.parse(pin("#{ctx}/keys/sites.json","1e1dfbbfbf3366392ebe68fddfcbbf0d6c39e6f8a18e7ef41cf73b8ddf14bbc5"))
records=JSON.parse(pin("#{ctx}/joined/records.json","d1770d4bfd5e8720ef1d08cf3f1f3b7d717115113bf1b403b5b3616c0dd04932"))
entry=records.fetch(records.index{|r|r["key"]=="::Book::Accessable#editable?"})
raise unless entry["expected"].one? && entry["original"].one?
Dir.mkdir(out)
FileUtils.cp_r("#{ctx}/joined/sig",out)
path="#{out}/#{entry["path"]}"
s=File.read(path)
decl=RBS::Parser.parse_signature(s).last.find{|d|d.name.to_s==entry["iface"]}
m=decl.members.grep(RBS::AST::Members::MethodDefinition).find{|x|x.name.to_s==entry["name"]}
raise unless branches(m)==entry["expected"]
loc=m.overloads.first.method_type.location
s[loc.start_pos...loc.end_pos]=entry["original"].first
File.write(path,s)
b,n=builder(out)
proof=sites.map do |site|
  checks=site.fetch("deps").map do |dep|
    next true if String===dep # Standalone cut keeps caller premises fixed.
    key,origin,type=dep
    owner,name=key.split(/[.#]/)
    method=b.public_send(key.include?("#") ? :build_instance : :build_singleton,n.fetch(owner)).methods.fetch(name.to_sym)
    bound(method,origin) && method.method_types.map{|t|t.type.return_type.to_s}==[type]
  end
  {active:checks,unique:true,shape:true,provider:site.fetch("type"),original:""}
end
file="#{out}/cut.json"
File.write(file,JSON.generate(proof))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewProjection.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
results=JSON.parse(log.lines.last)
raise results.inspect unless results.map(&:empty?)==[false,false,true,true]
keys="#{out}/cut.rbs"
File.write(keys,results.each_with_index.filter_map{|t,i|"type fragment_#{i} = #{t}\n" unless t.empty?}.join)
decls=RBS::Parser.parse_signature(File.read(keys)).last
raise unless decls.map{|d|d.type.to_s}==results.reject(&:empty?)
p [sites.size,decls.size]
