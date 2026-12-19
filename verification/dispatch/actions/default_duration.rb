require_relative "cache_store_paths"
root,prior,methods,index,owner,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==data["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
ctor=["::"+owner,false,"initialize"]
sites=ledger["rows"].select { _1["receiver"]=="singleton(::#{owner})" && _1["site"].last=="new" }
raise if sites.empty?
entries=[]
defs=[]
Dir.glob("app/**/*.{rb,erb}",base:root).sort.each do |path|
  src=File.read("#{root}/#{path}")
  next unless src.include?(owner)
  sha=Digest::SHA256.hexdigest(src)
  if path.end_with?(".erb")
    src.lines.each_with_index do |s,i|
      next unless s.include?(owner)
      raise unless s.scan(owner).one? && s.match?(/\b#{Regexp.escape(owner)}\.new\(['"][a-z0-9]+['"]\)/)
      entries << [path,sha,i+1,nil,"template assumption"]
    end
    next
  end
  tree=Prism.parse(src)
  raise unless tree.success?
  AssociationGuard.nodes(tree.value,Prism::ClassNode).each do |c|
    defs << [c,path,sha] if c.constant_path.slice==owner
  end
  AssociationGuard.nodes(tree.value,Prism::CallNode).each do |n|
    next unless n.receiver&.slice==owner && n.name==:new
    row=sites.find { |r| r["site"][0,2]==[path,sha] && r["site"][2].values_at("line","column")==[n.location.start_line,n.location.start_column] }
    raise unless row && row["candidates"]==["::#{owner}.new"]
    args=n.arguments.arguments
    raise unless (1..2).cover?(args.size) && args.none? { Prism::SplatNode===_1 || Prism::KeywordHashNode===_1 }
    entries << [path,sha,n.location.start_line,args[1]&.slice,row["site"]]
  end
end
raise unless entries.count { _1.last.is_a?(Array) }==sites.size && defs.one?
cl,path,sha=defs.first
init=cl.body.body.grep(Prism::DefNode).select { _1.name==:initialize }
raise unless init.one?
params=init.first.parameters
raise unless params.requireds.one? && params.optionals.one? && !params.rest && params.posts.empty?
opt=params.optionals.first
name=opt.name.to_s
values=entries.map { _1[3] || opt.value.slice }
raise unless values.all? { /\A[1-9]\d*\.(day|minutes)\z/.match?(_1) }
raise unless init.first.body.body.any? { _1.slice=="@#{name} = #{name}" }
raise unless cl.slice.scan(/@#{name}\s*=/).one?
raise unless cl.body.body.any? { |n| AssociationGuard.call(n,:attr_reader) && n.arguments.arguments.any? { _1.slice==":"+name } }
ids=values.map { "Numeric#"+_1.split(".").last }.uniq+["entries","default"]
type="::ActiveSupport::Duration"
changes=[]
unless ids.include?(ENV["REVOKE"])
  changes << [ctor,name,type]
  changes << [[ctor.first,false,name],nil,type] unless ENV["REVOKE"]=="reader"
end
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
unless changes.empty?
  file="_duration_nominal.rbs"
  raise if data["signatures"].key?(file)
  sig="class ActiveSupport::Duration\nend\n"
  File.write("#{out}/#{file}",sig)
  data["signatures"][file]=Digest::SHA256.hexdigest(sig)
end
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({entries:,values:,changes:,ids:,reader_ids:ids+["reader"],definition:[path,sha],boot:data["boot"],verified:false,rename:false,assumptions:["all app entries enumerated including literal ERB, no indirect or external construction","ordinary Numeric duration contracts and constant resolution","unchanged argument, unconditional initialization, stable ivar and reader"]}))
p changes,values
