require_relative "forward_catalog"
require "prism"
app,facts,root,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","38431c819e17169fb14a2ac6172ff3dd563caa544155e38fb2f4d59dec69f942")).first
view="app/views/books/_create_buttons.html.erb"
path="app/helpers/books_helper.rb"
src=pin("#{app}/#{path}","32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f")
erb=pin("#{app}/#{view}","c9eac705d13d9dc680ef00d187b8e2fd236260e1aacf154e41ea0b301c0b330b")
ts=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
def calls(text,name)
  tree=Prism.parse(text)
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  ns.grep(Prism::CallNode).select{|x|x.name==name}
end
helper=:book_part_create_button
actual=ts.flat_map do |t|
  next [] unless t["code"]
  calls("def render_template\n"+t["code"]+"\nend",helper).map do |n|
    raise unless t["path"]==view && !n.receiver && n.arguments.arguments.size==2
    arg=n.arguments.arguments.last
    raise unless Prism::ConstantReadNode===arg
    arg.slice
  end
end
raise unless actual==erb.scan(/book_part_create_button book, (\w+) do/).flatten && actual.size==3
sites=calls(src,:new).select{|x|x.slice=="kind.new"}
raise unless sites.one?
n=sites.first
site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
raise unless audit["missing"].include?(site)
b,map=builder(root)
entry=b.build_instance(map.fetch("::BooksHelper")).methods.fetch(helper)
raise unless entry.method_types.one?
kinds=entry.method_types.first.type.required_positionals.fetch(1).type.types.map do |t|
  raise unless RBS::Types::ClassSingleton===t
  t.name.to_s
end
raise unless kinds==actual.map{|k|"::"+k}
branches=kinds.map do |owner|
  m=b.build_singleton(map.fetch(owner)).methods.fetch(:new)
  raise owner unless bound(m,owner)
  applicable=m.method_types.filter_map do |o|
    t=o.type
    next if t.required_positionals.any? || t.trailing_positionals.any? || t.required_keywords.any? || o.block&.required
    raise unless RBS::Types::Intersection===t.return_type
    t.return_type.types.map(&:to_s)
  end
  {owner:owner,applicable:applicable}
end
r={kinds:kinds,branches:branches}
bad=branches.flat_map do |br|
  [r.merge(branches:branches-[br])]+[[],br[:applicable]+[["nil"]]].map do |alt|
    r.merge(branches:branches.map{|x|x==br ? br.merge(applicable:alt) : x})
  end
end
Dir.mkdir(out)
data="#{out}/rows.json"
File.write(data,JSON.generate([r]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ClassChoice.lean",data)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*9
audit["entries"]<<{site:site,deps:[view,path,"source","dispatch","effective_rbs",*actual.map{|k|"owner:"+k}]}
audit["missing"].delete(site)
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [branches,audit["entries"].size,audit["missing"].size]
