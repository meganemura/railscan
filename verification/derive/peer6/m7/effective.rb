require "json"
require "rbs"
require "open3"
root,out,*libraries=ARGV
loader=RBS::EnvironmentLoader.new
libraries.each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
by=env.class_decls.keys.to_h{|k|[k.to_s,k]}
expected,read=JSON.parse(File.read(root+"/certificate.json"))
raise unless expected==read && expected.size==613 && expected.map{|e|e["key"]}.uniq.size==613
parsed={}
before=[]
after=[]
expected.each do |e|
  path,owner,s,name=JSON.parse(e.fetch("key"))
  target=by.fetch(owner)
  kind=s=="true" ? :singleton : :instance
  d=builder.public_send(kind==:singleton ? :build_singleton : :build_instance,target)
  m=d.methods.fetch(name.to_sym)
  vis=e.fetch("visibility")
  vis=kind==:instance && name=="initialize" ? "private" : "public" if vis.empty?
  origins=(parsed[path] ||= RBS::Parser.parse_signature(File.read("#{root}/sig/#{path}")).last).filter_map do |decl|
    next unless [owner,owner+"::_Record"].include?(decl.name.to_s)
    next unless decl.members.grep(RBS::AST::Members::MethodDefinition).any?{|n|n.name.to_s==name && n.kind==kind}
    decl.name.to_s
  end
  raise unless origins.one?
  places=m.defs.map{|td|Pathname(td.member.location.buffer.name).realpath.relative_path_from(Pathname(root+"/sig").realpath).to_s}.uniq
  raise unless places==[path]
  before << e.merge("visibility"=>vis,"key"=>JSON.generate([e["key"],origins.first]))
  after << {"key"=>JSON.generate([e["key"],m.defined_in.to_s]),"visibility"=>m.accessibility.to_s,"branches"=>m.method_types.map(&:to_s)}
end
bad=before.zip(after).reject{|a,b|a==b}
p [RBS::VERSION,bad.size,bad.first]
raise unless bad.empty?
Dir.mkdir(out)
def verify(out,label,a,b)
  file="#{out}/#{label}.json"
  File.write(file,JSON.generate([a,b]))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Whole.lean"),file)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
raise unless verify(out,"effective",before,after)
record=after.index{|r|JSON.parse(r.fetch("key")).last.end_with?("::_Record")}
paired=after.index{|r|r["branches"].size>1}
hidden=after.index{|r|r["visibility"]=="private"}
[[record,"key","changed owner"],[paired,"branches",after[paired]["branches"].reverse],
 [hidden,"visibility","public"]].each_with_index do |(i,field,val),j|
  copy=after.dup
  copy[i]=copy[i].merge(field=>val)
  raise if verify(out,"mutant#{j}",before,copy)
end
p [after.size,after.sum{|e|e["branches"].size},after.count{|e|JSON.parse(e["key"]).last.end_with?("::_Record")}]
