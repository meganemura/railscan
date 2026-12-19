require_relative "forward_catalog"
app,facts,base,rails,out,cut=ARGV
raise if cut && cut!="unknown"
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
files=DATA.readlines.to_h{|l|sha,path=l.split;[path,sha]}
files.each{|path,sha|pin("#{rails}/#{path}",sha)}
types=pin("#{app}/app/models/leafable.rb","68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903")[/TYPES = %w\[([^\]]+)\]/,1].split
raise unless types.uniq.size==3
b,n=builder(base)
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[decoded certificate].each{|file|FileUtils.cp("#{base}/#{file}.json",out)}
rows=[]
edits=Hash.new{|h,k|h[k]=[]}
owners={"Leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
  "Edit"=>"82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0"}
owners.each do |model,sha|
  m=f["models"].find{|a|a["name"]==model}
  raise unless pin("#{app}/#{m["path"]}",sha).include?("delegated_type :leafable, types: Leafable::TYPES")
  assoc=m.fetch("associations").find{|a|a["name"]=="leafable"}
  raise unless assoc.values_at("macro","model","foreign_key","held")==["belongs_to",nil,"leafable_id",false]
  raise unless m["attributes"].any?{|a|a["name"]=="leafable_id" && a["reads"]=="::Integer"}
  generated=m.fetch("generated_methods").reject{|x|x["singleton"]}.to_h{|x|[x["name"],x]}
  raise unless generated.fetch("build_leafable")["parameters"]==[["rest","params"]]
  listed=f["expansions"]["delegated_types"].select{|a|a["model"]==model}
  raise unless listed.map{|a|a["listed"]}.sort==types.sort
  union=types.map{|t|"::"+t}.join(" | ")
  classes=types.map{|t|"singleton(::#{t})"}.join(" | ")
  nullable="(#{union})?"
  spec={"leafable"=>"() -> #{nullable}","leafable="=>"(#{nullable}) -> #{nullable}",
    "reload_leafable"=>"() -> #{nullable}","build_leafable"=>"(*untyped params) -> (#{union})",
    "leafable_class"=>"() ?{ (?) -> untyped } -> (#{classes})",
    "leafable_name"=>"() ?{ (?) -> untyped } -> ::String",
    "create_leafable"=>nil,"create_leafable!"=>nil}
  listed.each do |a|
    name=a["singular"]
    raise unless generated.key?(name) && generated.key?(name+"_id")
    spec[name]="() -> ::#{a["listed"]}?"
    spec[name+"_id"]="() ?{ (?) -> untyped } -> ::Integer?"
  end
  owner="::"+model
  methods=b.build_instance(n.fetch(owner)).methods
  spec.each do |name,desired|
    meth=methods.fetch(name.to_sym)
    origin=meth.defined_in.to_s
    raise unless [owner,owner+"::_Record"].include?(origin) && meth.accessibility==:public && meth.defs.one?
    member=meth.defs.first.member
    before=branches(member).fetch(0)
    raise unless meth.method_types.map(&:to_s)==[before]
    if desired.nil?
      raise if generated.key?(name)
    elsif cut && !name.end_with?("_id")
      desired=case name
      when "build_leafable" then "(*untyped params) -> untyped"
      when "leafable_name" then desired
      else before.sub(/ -> ::\w+\?$/," -> untyped")
      end
    end
    loc=member.location
    file=loc.buffer.name.to_s.delete_prefix(base+"/")
    raise file unless file.start_with?("sig/")
    edits[file]<<[loc.start_pos,loc.end_pos,desired ? "def #{name}: #{desired}" : ""]
    rows<<{owner:,name:,origin:,before:,desired:,slots:slots(member),sha:,types:}
  end
end
edits.each do |file,xs|
  path="#{out}/#{file}"
  bytes=File.read(path)
  xs.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes)
end
bb,nn=builder(out)
rows.each do |r|
  m=bb.build_instance(nn.fetch(r[:owner])).methods[r[:name].to_sym]
  if r[:desired]
    raise [r[:name],m&.method_types&.map(&:to_s)].inspect unless bound(m,r[:origin]) &&
      m.method_types.map(&:to_s)==[r[:desired]] && branches(m.defs.first.member)==[r[:desired]]
    r[:after]=slots(m.defs.first.member)
    raise unless r[:after].size==r[:slots].size
  else
    raise r[:name] if m
    r[:after]={}
  end
end
abort unless system("lean","#{__dir__}/RoleState.lean")
File.write("#{out}/roles.json",JSON.generate({rows:,files:,cut:cut,
  premises:"ordinary scalar id, constant identity, generated dispatch, unmodified inflector, no external constructors; closed mode requires aligned role cache, all discriminator and association writes in domain"}))
p [rows.size,rows.sum{|r|r[:slots].size},*[:slots,:after].map{|k|rows.sum{|r|r[k].values.count(true)}}]
__END__
3c90455e7279df62ac2acd0b813a5c02ffb1649e3a5970cef5f60c8ab0fc2848  belongs_to_association.rb
5ce310527dd73c2f74e118338a06d79a3c8f62a93b9258708ab0dc1abf39e335  belongs_to_polymorphic_association.rb
225d130fe4ba7dda30466f610a7022fc0178df1cf521c2028d8a56fb1e52e271  builder_belongs_to.rb
e63b06d9837d24d5543abfa2e7ead3c7c54197383e8de54d8c296c2b46492b7c  builder_singular_association.rb
3796e35b50925420ca69d53ceaf497535902d4b1b968b95d29ac3de448267c89  delegated.rb
14c118054b3fcbaa8744ac16fe30bae13ed97b75544a337c68e268dc8d491d6e  singular_association.rb
