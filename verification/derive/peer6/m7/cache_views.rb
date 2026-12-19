require_relative "forward_catalog"
require_relative "send_path"
facts,root,rails,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
ns=fs.fetch("namespaces").to_h{|r|[r.fetch("name"),r]}
groups=JSON.parse(pin("#{root}/refs.json","fae46117f372864c603d046382bdbffdbbf8ffbf65b565b260e9089b6c9e4883")).select{|r|r["name"]=="alert"}
groups << {"view"=>"::Sigfactory::Views::ApplicationMailer","hosts"=>["ApplicationMailer"]}
file="sig/_views.rbs"
lines=pin("#{root}/#{file}","c9d100bf0b94fa7ed66d58b02099010d91e2b768cece64e5ddf7142c6c60ac40").lines
cat=catalog(root)
cert=[]
refs=[]
result="::Array[::BasicObject]"
DATA.each_line do |line|
  name,owner,source,sha=line.split
  body=pin("#{rails}/#{source}",sha)
  raise unless body.include?("helper_method :#{name}") && body.include?("def #{name}")
  groups.flat_map{|r|r["hosts"]}.uniq.each do |h|
    v=fs.fetch("views").find{|x|x["owner"]=="::"+h}
    raise unless v.fetch("helper_methods").any?{|m|m["name"]==name && !m["singleton"] && m["visibility"]=="public"}
    path=walk(ns,h).uniq.map do |k|
      raise if ns.fetch(k).fetch("defined_methods").any?{|m|m["name"]==name && !m["singleton"]}
      {key:"::"+k,hit:false}
    end
    cert << {host:h,wrapper:"helper_method",name:,path:path+[{key:owner,hit:true}],owner:,inner:result,outer:result,source:,sha:}
  end
  groups.each do |r|
    _,m=cat.fetch(r["view"]+"#"+name)
    idx=m.location.start_line-1
    raise unless lines[idx]=="  def #{name}: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped\n"
    lines[idx]=lines[idx].sub(/untyped$/,result)
    refs << r.merge("name"=>name,"result"=>result)
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
File.write("#{out}/#{file}",lines.join)
b,keys=builder(out)
refs.each do |r|
  m=b.build_instance(keys.fetch(r["view"])).methods.fetch(r["name"].to_sym)
  raise unless m.defined_in.to_s==r["view"] && m.accessibility==:public &&
    m.method_types.map(&:to_s)==["(*untyped, **untyped) ?{ (?) -> untyped } -> "+r["result"]]
end
File.write("#{out}/api.json",JSON.generate(cert))
File.write("#{out}/refs.json",JSON.generate(refs))
p [cert.size,refs.size,refs.sum{|r|r["hosts"].size},lines.grep(/ -> untyped$/).size]
__END__
combined_fragment_cache_key ::AbstractController::Caching::Fragments cache_fragments.rb 1f7bfc8abaac6fee733c6a47e157522a4691fd1c77c91063eeafda07fc8d6175
view_cache_dependencies ::AbstractController::Caching cache_abstract.rb 6856c6e8abc8bcbe8780ba1cb02ee2a954c1f0d72833486289529b7904d5fc9b
