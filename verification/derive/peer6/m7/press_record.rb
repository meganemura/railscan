require_relative "forward_catalog"
require "prism"
require "rubygems/package"
app,facts,gem_path,root,out=ARGV
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("models")
assoc=models.find{|m|m["name"]=="Book"}.fetch("associations").find{|a|a["name"]=="leaves"}
raise unless assoc.values_at("macro","collection","held")==["has_many",true,false]
model="::"+assoc.fetch("model")
audit=JSON.parse(pin("#{root}/partition.json","ec45adebf8c1c9899e8876b12fc0c1fa79582b047d489ea152419fc7ad0ae326")).first
pin(gem_path,"bae298bda01db95788a4d6452f1670a3d198c6716c8d3727db9a95533deb7b7b")
Dir.mkdir(out)
Gem::Package.new(gem_path).extract_files("#{out}/parser")
$LOAD_PATH.unshift(File.expand_path("#{out}/parser/lib"))
require "front_matter_parser"
docs=Dir.glob("#{app}/app/assets/markdown/demo/*.md").sort.map do |f|
  raise f unless String===FrontMatterParser::Parser.parse_file(f)["title"]
  [f.delete_prefix(app+"/"),Digest::SHA256.file(f).hexdigest]
end
raise unless docs.size==14
path="app/models/book.rb"
pin("#{app}/#{path}","d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329")
pin("#{app}/app/models/demo_content.rb","e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756")
pin("#{app}/app/controllers/leafables_controller.rb","613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6")
pin("#{app}/app/controllers/pages_controller.rb","e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2")
sites=[]
callers=Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.flat_map do |f|
  file=f.delete_prefix(app+"/")
  tree=Prism.parse_file(f)
  raise f unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  ns.grep(Prism::CallNode).filter_map do |n|
    if file==path && n.slice=="leaves.create! leaf_params.merge(leafable: leafable)"
      sites<<JSON.generate([path,n.location.start_offset,"create!",n.location.end_offset])
    end
    next unless n.name==:press
    raise f unless n.arguments.arguments.size==2
    arg=n.arguments.arguments.last
    group=case file
    when "app/controllers/leafables_controller.rb"
      raise unless arg.slice=="leaf_params"
      "form"
    else
      raise f unless Prism::KeywordHashNode===arg && arg.elements.one?
      pair=arg.elements.first
      raise unless pair.key.value=="title"
      if file=="app/models/demo_content.rb"
        raise unless pair.value.slice=='front_matter["title"]'
        "document"
      else
        raise f unless Prism::StringNode===pair.value
        "literal"
      end
    end
    [file,n.location.start_offset,group,Digest::SHA256.file(f).hexdigest]
  end
end
raise unless sites.one? && audit["missing"].include?(sites.first)
p callers.map{|x|x[2]}.tally
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
file="#{out}/sig/leaf.rbs"
src=pin(file,"af76122c98a1f8efd9f67e2593c31c00fe2fed7d9cd57350c54f6802b38bc713")
pin("#{out}/sig/book.rbs","9a0f6e98f15cb7fd5ca8e3988c428e109314a99bd0f004432279c4a9763a64eb")
proxy=model+"::ActiveRecord_Associations_CollectionProxy"
inside=false
count=0
src=src.lines.map do |line|
  inside=line.start_with?("class #{proxy} ") if line.start_with?("class ")
  if inside && line.start_with?("  def create!: ")
    count+=1
    line.sub!("  def create!: ",'  def create!: ({ title: ::String, ?"title" => ::String, leafable: ::Page | ::Picture | ::Section } attributes) -> ::Leaf'+"\n             | ")
  end
  line
end.join
raise unless count==1
File.binwrite(file,src)
b,map=builder(out)
book=b.build_instance(map.fetch("::Book"))
press=book.methods.fetch(:press).method_types.first.type
target=book.methods.fetch(:leaves).method_types.first.type.return_type.to_s
raise unless proxy==target
m=b.build_instance(map.fetch(target)).methods.fetch(:create!)
raise unless bound(m,target)
fn=m.method_types.first.type
rec=fn.required_positionals.first.type
raise unless rec.fields.keys==[:title,:leafable] && rec.optional_fields.keys==["title"]
row={model:model,proxy:target,key:rec.fields.fetch(:title).to_s,extra:rec.optional_fields.fetch("title").to_s,
     kinds:press.required_positionals.first.type.types.map(&:to_s),targets:rec.fields.fetch(:leafable).types.map(&:to_s),
     result:fn.return_type.to_s,tailType:press.return_type.to_s}
bad=[row.merge(key:"nil"),row.merge(extra:"untyped"),row.merge(targets:row[:targets].drop(1)),row.merge(tailType:"::Book")]
file="#{out}/rows.json"
File.write(file,JSON.generate([row]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/PressRecord.lean",file)
raise [row,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
File.write("#{out}/callers.json",JSON.generate([docs,callers]))
audit["entries"]<<{site:sites.first,deps:([path,"dispatch","source","effective_rbs","role","form","association:leaves",
 "app/controllers/pages_controller.rb"]+docs.map(&:first)+callers.map(&:first)).uniq}
audit["missing"]-=sites
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
