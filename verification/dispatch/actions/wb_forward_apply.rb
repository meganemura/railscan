require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
models=JSON.parse(File.read(full+"/facts.json"))["models"].to_h{|m|["::"+m["name"],m]}
defs=Hash.new{|h,k|h[k]=[]}
edges=[]
Dir[base+"/**/*.rbs"].each do |path|
  src=File.read(path)
  RBS::Parser.parse_signature(src).last.each do |d|
    next unless d.is_a?(RBS::AST::Declarations::Class) || d.is_a?(RBS::AST::Declarations::Module)
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      label=m.annotations.map(&:string).find{|s|s.start_with?("forwards_to: ")}
      if label
        edges<<[path,d.name.to_s,m,label.delete_prefix("forwards_to: ")]
      else
        defs[d.name.to_s+(m.kind==:singleton ? "." : "#")+m.name.to_s]<<m
      end
    end
  end
end
edits={}
ledger=[]
edges.each do |path,receiver,m,key|
  next unless defs[key].one? && m.overloads.one?
  source=defs[key].first
  next unless !source.overloads.empty? && source.name==m.name
  old=m.overloads.first.method_type
  types=source.overloads.map(&:method_type)
  next unless old.type.return_type.to_s=="untyped" && types.all?{|t|t.type.return_type.to_s!="untyped"}
  model_name,kind=receiver.split("::ActiveRecord_",2)
  model=models.fetch(model_name)
  field={"Relation"=>"relation_methods","Associations_CollectionProxy"=>"proxy_methods"}.fetch(kind)
  hits=model.fetch(field).select{|r|r["name"]==m.name.to_s}
  owner=model["class_method_owners"].fetch(m.name.to_s)
  raise unless hits.one? && hits.first["visibility"]=="public" && !hits.first["singleton"]
  raise unless "::"+owner["owner"]+(owner["singleton"] ? "." : "#")+m.name.to_s==key
  shapes=[old,*types].map do |mt|
    f=mt.type
    raise unless f.optional_positionals.empty? && !f.rest_positionals && !f.rest_keywords && f.optional_keywords.empty? && f.trailing_positionals.empty?
    f.required_positionals.map{|p|["req",p.name.to_s]}+f.required_keywords.keys.map{|k|["keyreq",k.to_s]}
  end
  raise [key,shapes,hits].inspect unless shapes.uniq.one? && shapes.first==hits.first["parameters"]
  revoked=hold.include?(m.name.to_s) || hold.include?(field)
  ledger<<{receiver:,field:,key:,owner:,hit:hits.first,old:old.to_s,new:types.map(&:to_s),revoked:}
  next if revoked
  lines=edits[path] ||= File.readlines(path)
  line=lines.fetch(m.location.start_line-1)
  raise unless line.include?("forwards_to: "+key+"}") && line.sub!(old.location.source,types.map{|t|t.location.source}.join("\n    | "))
end
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
edits.each{|path,lines| RBS::Parser.parse_signature(lines.join); File.write(out+path.delete_prefix(base),lines.join)}
File.write(out+".json",JSON.pretty_generate({boot:,ledger:,hold:,verified:false,rename:false,
 assumptions:["fixed generated owner and public dispatch, no scope extension shadow or reload",
 "ordinary relation delegation preserves arguments and block, target result independent of scoping"]}))
p [edges.size,ledger.size,ledger.count{|e|!e[:revoked]}]
