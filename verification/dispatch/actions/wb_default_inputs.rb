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
FileUtils.cp_r(base,out)
error=out+"/oauth/error.rbs"
src=File.read(error)
names=src.scan(/^  def self\.(\w+): \(\?untyped description\).* -> ::Oauth::Error$/).flatten
raise unless names.size==5 && src.include?("def initialize: (::Symbol code, ?::String? description)")
ctors={}
edges=names.to_h{|name|[name,[]]}
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::DefNode===n && file=="app/models/oauth/error.rb" && names.include?(n.name.to_s)
      param=n.parameters.optionals.fetch(0)
      call=n.body.body.fetch(0)
      raise unless n.body.body.one? && param.name==:description && Prism::NilNode===param.value
      raise unless call.name==:new && !call.receiver && call.arguments.arguments.size==2
      key,fallback=call.arguments.arguments
      raise unless Prism::SymbolNode===key && Prism::OrNode===fallback &&
        Prism::LocalVariableReadNode===fallback.left && fallback.left.name==param.name && Prism::StringNode===fallback.right
      ctors[n.name.to_s]=n.location.start_line
    elsif Prism::CallNode===n && names.include?(n.name.to_s) && n.receiver&.slice=="Oauth::Error"
      raise if n.arguments
      edges.fetch(n.name.to_s)<<[file,n.location.start_line]
    end
    false
  end
end
raise unless ctors.keys.sort==names.sort && edges.values.none?(&:empty?)
names.each do |name|
  next if hold.intersect?(["all","factory",name])
  key="def self.#{name}: (?untyped description)"
  raise unless src.sub!(key,key.sub("untyped","::String?"))
end
RBS::Parser.parse_signature(src)
File.write(error,src)
rules=[
 ["leaf/editable","dup_leafable_with_attachments","untyped leafable","(::Page | ::Picture | ::Section) leafable","types"],
 ["positionable","position_as_percentage","} -> untyped","} -> ::Numeric","count"]]
rules.each do |file,name,old,new_type,dep|
  next if hold.intersect?([dep,"all"])
  path=out+"/"+file+".rbs"
  text=File.read(path)
  row=text.lines.find{|l|l.include?("def #{name}:") && l.include?(old)} or raise
  text.sub!(row,row.sub(old,new_type))
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,held:hold,rules:rules,ctors:ctors,edges:edges,
 requires:{factory:"ordinary constructor dispatch accepts String? per existing signature. Supplied String survives or nil becomes String. Current omitted entries bind only nil.",
 types:"loaded non-null delegated target, closed edit caller and declared classes",
 count:"ordinal Integer, standard float operations and ungrouped sibling count. Numeric upper bound only"},
 verified:false,rename:false}))
