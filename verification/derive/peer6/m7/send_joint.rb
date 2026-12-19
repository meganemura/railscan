require_relative "forward_catalog"
base,inner,app,api,flash,root,out=ARGV
trees=[base,root].map{|r|Dir.glob("sig/**/*.rbs",base:r).sort}
raise unless trees.first==trees.last
file="sig/_views.rbs"
trees.first.each{|path|raise path unless path==file || FileUtils.compare_file("#{base}/#{path}","#{root}/#{path}")}
before,after=[base,root].map{|r|File.readlines("#{r}/#{file}")}
raise unless before.size==after.size
builder,names=builder(root)
refs=[]
cert=[]
expected=before.dup
[app,api,flash,root].each do |dir|
  cert.concat(JSON.load_file(dir==app ? inner : "#{dir}/api.json"))
  refs.concat(JSON.load_file("#{dir}/refs.json"))
end
index=refs.to_h{|r|[r.values_at("view","name"),r]}
raise unless index.size==refs.size
app_names=JSON.load_file("#{app}/refs.json").map{|r|r.fetch("name")}.uniq
got=[]
RBS::Parser.parse_signature(after.join).last.grep(RBS::AST::Declarations::Class).each do |d|
  k=d.name.to_s
  defn=builder.build_instance(names.fetch(k))
  d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    name=m.name.to_s
    row=index.delete([k,name])
    raise name unless row
    i=m.location.start_line-1
    raise unless before[i]=="  def #{name}: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped\n"
    arg=app_names.include?(name) ? "bot" : "untyped"
    sig="(*#{arg}, **#{arg}) ?{ (?) -> untyped } -> "+row.fetch("result")
    expected[i]="  def #{name}: #{sig}\n"
    actual=defn.methods.fetch(m.name)
    raise name unless actual.defined_in.to_s==k && actual.accessibility==:public &&
      branches(m)==[sig] && actual.method_types.map(&:to_s)==[sig]
    got << row.merge("result"=>actual.method_types.first.type.return_type.to_s)
  end
end
raise unless index.empty? && expected==after && got.size==687
Dir.mkdir(out)
File.write("#{out}/cert.json",JSON.generate(cert))
File.write("#{out}/refs.json",JSON.generate(got))
p [trees.first.size,got.size,cert.size,got.sum{|r|r["hosts"].size},got.map{|r|r["result"]}.tally]
