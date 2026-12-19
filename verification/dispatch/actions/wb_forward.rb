require "rbs"
require "json"
require "digest"
require "fileutils"
full,prior,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless JSON.parse(File.read(prior+".json"))["boot"]==boot
models=JSON.parse(File.read(full+"/facts.json"))["models"].to_h { ["::"+_1["name"],_1] }
def signatures(dir)
  result=Hash.new { |h,k| h[k]=[] }
  Dir.glob("**/*.rbs",base:dir).each do |file|
    RBS::Parser.parse_signature(File.read("#{dir}/#{file}")).last.each do |d|
      next unless d.respond_to?(:members)
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        result[[d.name.to_s,m.kind,m.name.to_s]] << [file,m]
      end
    end
  end
  result
end
index=signatures(prior)
base=signatures(full+"/sig/sigfactory")
plans=[]
holds=[]
index.each do |(host,kind,name),defs|
  next unless kind==:instance && defs.size==1
  file,m=defs.first
  ref=m.annotations.map(&:string).grep(/\Aforwards_to: /)
  next unless ref.size==1 && m.overloads.size==1
  loc=m.overloads.first.method_type.type.return_type.location
  next unless loc.source=="untyped"
  match=/\A(.+)::(ActiveRecord_Relation|ActiveRecord_Associations_CollectionProxy)\z/.match(host)
  next unless match && (model=models[match[1]])
  owner=model["class_method_owners"][name]
  next unless owner
  key=["::"+owner["owner"],owner["singleton"] ? :singleton : :instance,name]
  next unless index.key?(key) && index[key].size==1 && base[key].size==1
  src,parent=index[key].first
  next unless parent.overloads.size==1 && base[key].first.last.overloads.size==1
  type=parent.overloads.first.method_type.type.return_type.location.source
  next if type.include?("untyped") || base[key].first.last.overloads.first.method_type.type.return_type.location.source!="untyped"
  table=match[2]=="ActiveRecord_Relation" ? "relation_methods" : "proxy_methods"
  exposed=model[table].select { _1["name"]==name && _1["visibility"]=="public" }
  expected="forwards_to: "+key.first+(owner["singleton"] ? "." : "#")+name
  unless exposed.size==1 && ref.first==expected && %w[::String ::String? ::Integer].include?(type)
    holds << [host,name,ref,owner,exposed]
    next
  end
  plans << {host:,name:,file:,type:,target:key,observed:exposed.first,span:[loc.start_pos,loc.end_pos],
    ids:[expected,host+":lookup",Digest::SHA256.file("#{prior}/#{src}").hexdigest,"scope preserves scalar"]}
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
FileUtils.cp_r(prior,out)
changes.group_by { _1[:file] }.each do |file,group|
  text=File.read("#{out}/#{file}")
  group.sort_by { _1[:span] }.reverse_each do |row|
    a,b=row[:span]
    raise unless text[a...b]=="untyped"
    text[a...b]=row[:type]
  end
  RBS::Parser.parse_signature(text)
  File.write("#{out}/#{file}",text)
end
File.write(out+".json",JSON.pretty_generate({boot:,plans:,holds:,changes:,verified:false,rename:false,assumes:["prior return premises, standard AR forwarding and public lookup, no interception, scope preserves scalar results"]}))
p changes.map { _1[:name] }.tally,holds.size
