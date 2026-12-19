require "json"
require "rbs"
require "open3"
root,out=ARGV
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
by=env.class_decls.keys.to_h{|k|[k.to_s,k]}
require "digest"
require "tmpdir"
bottom=ARGV[2]=="bot"
sha=bottom ? "e0c43366c1472d752c6a551aad2ba1ee189e884b06476c06871f2429d2c1aeb2" : "072bc093499cbcc9070142eaaa3395198600a2212ccc83f1a0dbe9e98a765df0"
raise unless Digest::SHA256.file("#{root}/decoded.json").hexdigest==sha
rows=JSON.parse(File.read("#{root}/decoded.json"))
edges={94=>[110],97=>[113],100=>[116],103=>[137],519=>[499],
       362=>[782,857,408],786=>[:leaf],811=>[:leaf],861=>[:leaf]}
def atoms(t)
  case t
  when RBS::Types::Optional then atoms(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|atoms(x)}
  else
    raise unless %w[bool ::String ::ActiveSupport::StringInquirer ::ActiveSupport::HashWithIndifferentAccess].include?(t.to_s)
    [t.to_s]
  end
end
lookup=lambda do |id,name|
  owner,side,selector,slot=id==:leaf ? ["::Leaf","false","title","return"] : rows.fetch(id-2).fetch("key")
  raise unless [side,selector,slot]==["false",name,"return"]
  m=builder.build_instance(by.fetch(owner)).methods.fetch(name.to_sym)
  raise unless m.method_types.one?
  f=m.method_types.first.type
  raise unless f.is_a?(RBS::Types::Function)
  f
end
certs=edges.map do |id,ids|
  name=rows.fetch(id-2)["key"][2]
  wrapper=lookup.call(id,name)
  raise unless wrapper.rest_positionals && wrapper.rest_keywords
  if bottom
    raise unless [wrapper.rest_positionals,wrapper.rest_keywords].all?{|p|p.type.is_a?(RBS::Types::Bases::Bottom)}
    raise unless wrapper.required_positionals.empty? && wrapper.optional_positionals.empty? &&
      wrapper.trailing_positionals.empty? && wrapper.required_keywords.empty? && wrapper.optional_keywords.empty?
  end
  targets=ids.map do |i|
    f=lookup.call(i,name)
    zero=f.required_positionals.empty? && f.optional_positionals.empty? && f.trailing_positionals.empty? &&
      f.required_keywords.empty? && f.optional_keywords.empty? && !f.rest_positionals && !f.rest_keywords
    {zero:zero,returns:atoms(f.return_type)}
  end
  {id:id,ids:ids,targets:targets,result:atoms(wrapper.return_type)}
end
bad=certs.flat_map do |c|
  c[:targets].each_index.flat_map do |i|
    [:zero,:returns].map do |field|
      copy=Marshal.load(Marshal.dump(c))
      copy[:targets][i][field]=field==:zero ? false : ["::Uncovered"]
      copy
    end
  end
end
File.write(out,JSON.pretty_generate(certs+bad),mode:"wx")
Dir.mktmpdir do |tmp|
  env={"LEAN_PATH"=>tmp,"FORWARD_CERT"=>File.expand_path(out)}
  FileUtils.cp(["BranchCover","ForwardDomain"].map{|n|"#{__dir__}/#{n}.lean"},tmp)
  [["-o","BranchCover.olean","BranchCover.lean"],["ForwardDomain.lean"]].each do |args|
    log,status=Open3.capture2e(env,"lean",*args,chdir:tmp)
    puts log
    raise unless status.success? && !log.include?("sorryAx")
    raise if args.one? && JSON.parse(log.lines.last)!=[true]*certs.size+[false]*bad.size
  end
end
