require "prism"
require "rbs"
require "digest"
require "json"
require "fileutils"
require "tmpdir"
require "rbconfig"
def unpack(source,owner,name)
  decls=RBS::Parser.parse_signature(source).last.select { _1.name.to_s=="::"+owner }
  raise unless decls.one?
  defs=decls.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:singleton && _1.name==name }
  raise unless defs.one? && !defs.first.overloading?
  defs.first
end
def edge(n,reader)
  return unless Prism::CallNode===n && %i[new create!].include?(n.name)
  return if n.block || n.safe_navigation? || !n.receiver.is_a?(Prism::ConstantReadNode)
  args=n.arguments&.arguments
  return unless args&.one?
  arg=args.first
  return unless Prism::CallNode===arg && arg.name.to_s==reader && !arg.receiver && !arg.arguments && !arg.block
  [n.receiver.name.to_s,n.name,n.location.start_line,n.location.start_column]
end
return unless $PROGRAM_NAME==__FILE__
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
f=JSON.parse(File.read(full+"/facts.json"))
models=f["models"].to_h { [_1["name"],_1] }
changes=[]
held=[]
targets={}
Dir.mktmpdir do |tmp|
  trial=tmp+"/trial"
  # Re-extract against the original signatures; merge only the exact missing method.
  system({"HOLD"=>nil,"REVOKE"=>nil},RbConfig.ruby,__dir__+"/wb_permit_exits.rb",root,full,full+"/sig/sigfactory",trial,exception:true)
  candidates=JSON.parse(File.read(trial+".json")).fetch("changes")
  dest=out
  out=tmp+"/result"
  FileUtils.cp_r(base,out)
  candidates.each do |plan|
    next unless plan["file"].end_with?("_controller")
    path=out+"/"+plan["file"]+".rbs"
    src=File.read(path)
    prefix="  private def #{plan["name"]}: () ?{ (?) -> untyped } -> "
    next unless src.lines.one? { _1.chomp==prefix+"untyped" }
    tree=Prism.parse_file(root+"/"+plan["site"].first)
    sites=[]
    tree.value.breadth_first_search { |n| e=edge(n,plan["name"]); sites << e if e; false }
    next unless sites.one?
    owner,name,*pos=sites.first
    next if [owner,name.to_s,*plan["deps"]].include?(ENV["REVOKE"])
    unless models.key?(owner)
      held << [owner,name,"not a boot model"]
      next
    end
    model=models.fetch(owner)
    raise if model["class_method_owners"].key?(name.to_s)
    stem=model["path"].delete_prefix("app/models/").delete_suffix(".rb")
    file=out+"/"+stem+".rbs"
    original=File.read(file)
    m=unpack(original,owner,name)
    old=m.overloads.map { _1.method_type.location.source }
    types=m.overloads.map { _1.method_type.type.return_type.to_s }.uniq
    expected=name==:new ? "::#{owner} & ::#{owner}::_Unsaved" : "::#{owner}"
    raise unless types==[expected] && old.none? { _1.include?("::ActionController::Parameters") }
    raise if targets[[owner,name]]
    targets[[owner,name]]=true
    # Nominal Parameters is not a proof of permission. This is a conditional normal-exit arm.
    sig="(::ActionController::Parameters attributes) -> ("+expected+")"
    original.insert(m.location.end_pos,"\n    | "+sig)
    updated=unpack(original,owner,name).overloads.map { _1.method_type.location.source }
    raise unless updated==old+[sig]
    File.write(file,original)
    src.sub!(prefix+"untyped",prefix+"::ActionController::Parameters")
    RBS::Parser.parse_signature(src)
    File.write(path,src)
    changes << {plan:,target:[owner,name],pos:,sig:,old:Digest::SHA256.hexdigest(old.join("\n"))}
  end
  FileUtils.cp_r(out,dest)
  out=dest
end
File.write(out+".json",JSON.pretty_generate({boot:,changes:,held:,verified:false,rename:false,
 assumes:["ordinary Rails constructor, no override or constant shadow","single Parameters argument; no block",
 "permit chain and ordinary reject/with_defaults preserve permission","no permission guarantee from nominal type; forbidden or invalid input may raise",
 "global research overload affects other sites too; no claim of site isolation"]}))
p changes.map { _1[:target] }
