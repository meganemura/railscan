require_relative "cache_store_paths"

# Disposable checker input, never an executable rewrite. The synthetic
# selector models only iteration. Keep actual dispatch in the source ledger.
base,evidence,union,out=ARGV
raise if File.exist?(out)
proof=JSON.parse(File.read(evidence))
raise unless proof["inputs"][1]==Digest::SHA256.file(union).hexdigest
results=proof["results"]
raise if results.empty?
signature=JSON.parse(File.read(union))
FileUtils.mkdir_p(out)
%w[Steepfile app sig negative.json before.json].each { FileUtils.cp_r("#{base}/#{_1}",out) }
bindings=[]
results.group_by { _1["site"]["candidates"] }.each_with_index do |(targets,group),i|
  raise unless targets.one?
  owner,name=targets.first.split("#")
  key=[owner,false,name]
  plan=signature.fetch("changes").select { _1.first==key }
  raise unless plan.one?
  projected=group.map { _1["path"]["normal"] }.uniq
  raise unless projected.one? && projected.first.start_with?("::Array[")
  tag="_p"+i.to_s
  raise if tag.size>name.size
  tag=tag.ljust(name.size,"_")
  files=Dir["#{out}/sig/sigfactory/**/*.rbs"].select { File.read(_1).include?("class #{owner} ") || File.read(_1).include?("class #{owner}\n") }
  raise unless files.one?
  rbs=File.read(files.first)
  old="  def #{name}: () ?{ (?) -> untyped } -> untyped"
  raise unless rbs.lines.count { _1.chomp==old }==1 && !rbs.include?(tag)
  rbs.sub!(old,"#{old.delete_suffix('untyped')}#{plan.first.last}\n  include ::IterationProjection#{i}")
  rbs << "\nmodule ::IterationProjection#{i}\n  def #{tag}: () -> #{projected.first}\nend\n"
  RBS::Parser.parse_signature(rbs)
  File.write(files.first,rbs)
  group.group_by { _1["site"]["site"].first }.each do |path,rows|
    file="#{out}/#{path}"
    src=File.binread(file)
    sha=Digest::SHA256.hexdigest(src)
    tree=Prism.parse(src)
    raise unless tree.success? && !src.include?(tag)
    rows.each do |r|
      _,digest,a,b,selector=r["site"]["site"]
      raise unless digest==sha && selector==name && r.dig("on_none","yields")==0
      hosts=AssociationGuard.nodes(tree.value,Prism::CallNode).select { AssociationGuard.span(_1)==r["span"] && _1.name.to_s==r["host"] }
      raise unless hosts.one? && %w[map each].include?(r["host"])
      n=hosts.first.receiver
      raise unless AssociationGuard.span(n)==[a,b].flat_map { _1.values_at("line","column") } && n.message_loc.slice==name
      loc=n.message_loc
      src[loc.start_offset...loc.end_offset]=tag
      bindings << {site:r["site"],host:r["host"],effective:projected.first,synthetic:tag,ids:r["ids"]}
    end
    raise unless Prism.parse(src).success?
    File.binwrite(file,src)
  end
end
File.write(out+"/bindings.json",JSON.pretty_generate({bindings:,verified:false,rename:false,synthetic:true,
  evidence:Digest::SHA256.file(evidence).hexdigest,assumptions:proof["assumptions"]}))
