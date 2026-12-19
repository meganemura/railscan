require_relative "mint_replay"
require "open3"
require "fileutils"
app,base,out=ARGV
spec=JSON.parse(pin("#{base}/ledger.json","7b394a9a037f37407565b04910ab958f3a9457eeb7b8a92ead133eeede31cc25"))
src=JSON.parse(pin("#{base}/struct.json","85ee04d089e34ff539cdceecde142b37c772837695db6b224f2d37cb8c62d029")).take(2)
owners=JSON.parse(pin("#{base}/readers.json","6cf6f5cb00278337e0c4f3d27f78b69043a6427ef4e9b31907ec81ca2514e063"))
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[certificate.json decoded.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
pending=spec.fetch("pins").zip(src,owners).map do |(path,sha,stem,name,call),c,(owner,readers)|
  fields=c.fetch("fields")
  types=c.fetch("arguments")
  nodes=[Prism.parse(pin("#{app}/#{path}.rb",sha)).value]
  matched=[]
  until nodes.empty?
    n=nodes.pop
    nodes.concat(n.compact_child_nodes)
    matched<<n if Prism::CallNode===n && n.slice==call
  end
  raise unless matched.one? && matched.first.name==:new
  file="#{out}/sig/#{stem}/#{name.downcase}.rbs"
  raw=File.read(file)
  old=fields.map{|k|"?untyped #{k}"}.join(", ")
  fresh=fields.zip(types).map{|k,t|"?#{t} #{k}"}.join(", ")
  raise unless raw.sub!("def self.new: (#{old})"){"def self.new: (#{fresh})"}
  File.write(file,raw)
  [owner,fields,types,matched.first.arguments.arguments.size,readers]
end
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
bad=[]
good=pending.map do |owner,fields,types,n,expected|
  key=env.class_decls.keys.find{|k|k.to_s==owner}
  m=builder.build_singleton(key).methods.fetch(:new)
  raise owner unless m.method_types.size==2 && m.accessibility==:public
  pos=m.method_types.map(&:type).select{|t|!t.optional_positionals.empty?}
  raise unless pos.one? && pos.first.required_positionals.empty?
  ctor=pos.first.optional_positionals.map{|a|[a.name.to_s,a.type.to_s]}
  im=builder.build_instance(key).methods
  readers=fields.map do |k|
    hit=im.fetch(k.to_sym)
    raise unless hit.defined_in==key && hit.accessibility==:public && hit.method_types.one?
    [k,hit.method_types.first.type.return_type.to_s]
  end
  raise unless readers==expected
  cert={fields:fields,source:types,supplied:n,constructor:ctor,readers:readers,closed:true,typedWrites:true}
  bad.concat([cert.merge(supplied:n-1),cert.merge(typedWrites:false),cert.merge(closed:false),
              cert.merge(constructor:ctor.reverse),cert.merge(readers:readers.reverse)])
  cert
end
file="#{out}/state.json"
File.write(file,JSON.generate(good+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"StructState.lean"),file)
puts log
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*2+[false]*10
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},pins:spec["pins"],parent:spec["requires"],
  requires:["only pinned full positional calls, no omitted inputs or other constructors",
    "alias writes preserve declared slot types; nested values retain their bounds",
    "exclude open clients, untyped writer and inherited Struct operations from applicability"]}))
