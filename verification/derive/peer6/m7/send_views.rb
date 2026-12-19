require_relative "forward_catalog"
facts,root,input,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
rows=JSON.parse(pin(input,"19e5fe5872dcf8288fe4c9e09ccefd6ca5e759136b7c7a6416fe3c5830ee9cf6"))
groups=rows.map{|r|r["host"]}.uniq.to_h{|h|["::Sigfactory::Views::"+h,[h]]}
fs.fetch("templates").map{|t|t.fetch("owners").sort}.uniq.each do |os|
  next unless os.size>1
  k="::Sigfactory::Shared::View"+Digest::SHA256.hexdigest(os.join(" "))[0,12]
  raise if groups.key?(k)
  groups[k]=os.map{|o|o.delete_prefix("::")}
end
file="sig/_views.rbs"
lines=pin("#{root}/#{file}","7cb5e129101e77f074758829493085775631c2484875b4075c360e3b8cada379").lines
cat=catalog(root)
refs=[]
groups.each do |key,hosts|
  rows.map{|r|r["name"]}.uniq.each do |name|
    selected=hosts.map{|h|rows.find{|r|r["host"]==h && r["name"]==name}}
    k=key+"#"+name
    next if selected.include?(nil) && !cat.key?(k)
    _,m=cat.fetch(k)
    idx=m.location.start_line-1
    raise unless lines[idx]=="  def #{name}: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped\n"
    sig=selected.map{|r|branches(cat.fetch("::"+r.fetch("wrapper")+"#"+name)[1])}.uniq
    raise unless sig.one? && sig.first.one?
    lines[idx]="  def #{name}: #{sig.first.first}\n"
    refs << {view:key,hosts:,name:,result:selected.first.fetch("outer")}
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
File.write("#{out}/#{file}",lines.join)
b,keys=builder(out)
refs.each do |r|
  m=b.build_instance(keys.fetch(r[:view])).methods.fetch(r[:name].to_sym)
  raise unless m.defined_in.to_s==r[:view] && m.accessibility==:public &&
    m.method_types.map(&:to_s)==["(*bot, **bot) ?{ (?) -> untyped } -> "+r[:result]]
end
File.write("#{out}/refs.json",JSON.generate(refs))
p [refs.size,refs.sum{|r|r[:hosts].size},lines.grep(/ -> untyped$/).size]
