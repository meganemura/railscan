require_relative "forward_catalog"
app,src,facts,base,calls,core,out=ARGV
model=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["models"].find{|m|m["name"]=="User"}
raise unless pin("#{app}/#{model["path"]}","32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3").include?("has_secure_password validations: false")
pin("#{src}/activemodel/lib/active_model/secure_password.rb","3ae699a5136e067b5ea7f21e1ac123e5fe3e111aed9a9a5387e6bd78d4f4369f")
raise unless model["attributes"].any?{|a|a["name"]=="password_digest" && a["writes"]=="::String"}
tests=JSON.parse(pin(calls,"eea7043bc1da66d638e1f741ac87272aa07269c29e2aefb8671b83e5f01257f0"))
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
path="#{out}/sig/user.rbs"
text=pin(path,"d1ec94ae2e63fd0456896dc26f5d4c1e4b03cb1f4ecca256d27009422ab195e2")
names=%w[password password_challenge password_confirmation]
names.each do |name|
  param=name=="password" ? " unencrypted_password" : ""
  ret=name=="password" ? "::String?" : "::String"
  gen=model["generated_methods"].select{|m|m["name"]==name+"=" && !m["singleton"]}
  raise unless gen.one? && gen.first["visibility"]=="public" && gen.first["parameters"]==[["req",*param.split]]
  tail=" ?{ (?) -> untyped } -> "
  raise unless text.sub!("def #{name}=: (untyped#{param})#{tail}untyped","def #{name}=: (::String#{param})#{tail}#{ret}")
  raise unless text.scan("?#{name}: untyped").size==28
  text.gsub!("?#{name}: untyped","?#{name}: ::String")
end
File.binwrite(path,text)
b,map=builder(out)
user=b.build_instance(map.fetch("::User"))
entries=names.map do |key|
  m=user.methods.fetch((key+"=").to_sym)
  raise unless bound(m,"::User") && m.method_types.one?
  fn=m.method_types.first.type
  {key:key,kind:key=="password" ? "derived" : "accessor",input:fn.required_positionals.fetch(0).type.to_s,output:fn.return_type.to_s}
end
groups=[[user,%i[assign_attributes update update!]],[b.build_singleton(map.fetch("::User")),%i[new create create!]]]
%w[ActiveRecord_Relation ActiveRecord_Associations_CollectionProxy].each do |k|
  groups<<[b.build_instance(map.fetch("::User::"+k)),%i[new build create create!]]
end
count=0
groups.each do |d,methods|
  methods.each do |name|
    types=d.methods.fetch(name).method_types.map(&:type)
    hashes=types.filter_map do |fn|
      next fn.optional_keywords if fn.optional_keywords.key?(:password)
      r=fn.required_positionals.first&.type
      r.optional_fields if RBS::Types::Record===r && r.optional_fields.key?(:password)
    end
    raise name.to_s unless hashes.size==2
    hashes.each do |h|
      entries.each do |e|
        v=h.fetch(e[:key].to_sym)
        v=v.type if RBS::Types::Function::Param===v
        raise unless v.to_s==e[:input]
        count+=1
      end
    end
  end
end
packets=tests.map{|r|{packet:r,enabled:true,entries:entries}}
cut=packets.map{|r|r.merge(enabled:false)}
bad=packets.map{|r|r.merge(entries:entries.map{|e|e.merge(output:"Other")})}
file="#{out}/sites.json"
File.write(file,JSON.generate(packets+cut+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/VirtualWriter.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last).each_slice(23).to_a
p [count,flags.map{|a|a.count(true)}]
raise unless flags.map{|a|a.count(true)}==[19,15,15] && flags[1]==flags[2]
changed=tests.zip(flags[0],flags[1]).select{|_,a,b|a!=b}
raise unless changed.all?{|r,a,b|a && !b && r["site"].first.start_with?("test/") && r["site"].last=="User"}
File.write("#{out}/accepted.json",JSON.generate(flags))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
