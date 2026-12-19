require_relative "alias_graph"
require_relative "forward_catalog"
require "prism"
app,facts,final,out,*snapshots=ARGV
audit=JSON.parse(pin("#{final}/partition.json","d07d96313ef40635d707b6cc7d0194046c8fce12ea45ad320e508c756eb03973")).first
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
templates=f["templates"].to_h{|t|[t["path"],"def render_template\n"+t["code"].to_s+"\nend"]}
nodes={}
targets=audit["entries"].map do |e|
  path,start,selector,stop=JSON.parse(e["site"])
  ns=nodes[path]||=begin
    tree=Prism.parse(templates.fetch(path){File.binread("#{app}/#{path}")})
    raise path unless tree.success?
    queue=[tree.value]
    queue.each{|n|queue.concat(n.compact_child_nodes)}
    queue.grep(Prism::CallNode)
  end
  hits=ns.select{|n|n.location.start_offset==start && n.location.end_offset==stop && n.name.to_s==selector}
  raise unless hits.one?
  receiver=hits.first.receiver&.slice
  singleton=true
  names=case receiver
  when nil
    owner=if path=="app/models/oauth/error.rb" then "Oauth::Error"
      elsif path=="app/models/embed_provider.rb" then "EmbedProvider"
      elsif path=="app/models/qr_code_link.rb" then "QrCodeLink"
      else f["models"].find{|m|m["path"]==path}.fetch("name")
      end
    [owner]
  when "kind" then %w[Page Picture Section]
  when "leaves"
    singleton=false
    ["Leaf::ActiveRecord_Associations_CollectionProxy"]
  when "edits.revision","edits.trash"
    singleton=false
    ["Edit::ActiveRecord_Relation"]
  when "Rails::Html::FullSanitizer" then ["Rails::HTML4::FullSanitizer"]
  when "FakeHttp" then ["ClientMetadataDocumentTestHelper::FakeHttp"]
  when "Resolution" then ["EmbedProvider::Resolution"]
  when "Response" then ["ClientMetadataDocumentTestHelper::FakeHttp::Response"]
  when /\AStruct\.new/ then []
  else [receiver.delete_prefix("::")]
  end
  [e["site"],names.map{|name|["::"+name,singleton,selector]}]
end
raise unless targets.size==140 && targets.count{|_,ks|ks.empty?}==1
def environment(root,libs)
  loader=RBS::EnvironmentLoader.new
  libs.each{|name|loader.add(library:name)}
  loader.add(path:Pathname("#{root}/sig"))
  RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
end
def project(b,targets)
  targets.flat_map do |site,ks|
    ks.map do |owner,singleton,name|
      id=RBS::TypeName.parse(owner)
      d=singleton ? b.build_singleton(id) : b.build_instance(id)
      m=d.methods.fetch(name.to_sym)
      raise site unless m.accessibility==:public
      {key:JSON.generate([site,owner,singleton,name,m.defined_in.to_s]),visibility:"public",branches:m.method_types.map(&:to_s)}
    end
  end
end
Dir.mkdir(out)
File.write("#{out}/targets.json",JSON.generate(targets))
combined=environment(final,%w[logger forwardable tempfile])
after=project(combined,targets)
final_graph=alias_snapshot(combined,after)
prior_graph=[]
File.write("#{out}/after.json",JSON.generate(after))
p [after.size,after.sum{|x|x[:branches].size}]
ends=[75,76,92,101,103,105,112,118,125,127,131,133,139,140]
raise unless snapshots.length==ends.length-1
before=[]
start=0
(snapshots+[final]).zip(ends).each_with_index do |(root,stop),i|
  libs=case i
  when 8 then %w[forwardable]
  when 10 then %w[tempfile]
  when 12 then %w[logger]
  else []
  end
  env=environment(root,libs)
  chunk=project(env,targets[start...stop])
  prior_graph.concat(alias_snapshot(env,chunk))
  before.concat(chunk)
  start=stop
  GC.start
end
file="#{out}/joined.json"
File.write(file,JSON.generate([before,after]))
changes=before.zip(after).reject{|x,y|x==y}
p [changes.size,changes.map{|x,_|JSON.parse(x[:key])[1]}.tally]
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Whole.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)
File.write("#{out}/graphs.json",JSON.generate([prior_graph,final_graph]))
raise unless prior_graph==final_graph
p final_graph.flat_map{|e|e[:nodes].map{|n|n[:name]}}.tally
