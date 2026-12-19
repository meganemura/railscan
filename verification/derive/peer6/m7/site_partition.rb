require_relative "forward_catalog"
require "prism"
app,facts,inventory,joined,factory,edges,schema,templates,signed,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
models,other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1"))
sources=Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.map{|p|[p.delete_prefix(app+"/"),File.binread(p)]}
sources+=f["templates"].filter_map{|t|[t["path"],"def render_template\n"+t["code"]+"\nend"] if t["code"]}
classes=f["models"].map{|x|x["name"]}
ids=[]
spans=Hash.new{|h,k|h[k]=[]}
mapping={}
sources.each do |path,text|
  tree=Prism.parse(text)
  raise path unless tree.success?
  nodes=[tree.value]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  nodes.grep(Prism::CallNode).each do |n|
    next unless %i[new create create!].include?(n.name)
    owner=n.receiver&.slice&.delete_prefix("::")
    id=[path,n.location.start_offset,n.name.to_s]
    ids<<id
    spans[id]<<n.location.end_offset
    next unless classes.include?(owner)
    key=JSON.generate([path,n.location.start_line,n.name.to_s,owner])
    raise key if mapping.key?(key)
    mapping[key]=id
  end
end
raise unless mapping.keys==models.map{|k,_|JSON.generate(k)} && ids-mapping.values==other && ids.size==140
rows=[]
add=lambda{|id,deps|rows<<{site:JSON.generate(id),deps:(deps+[id.first,"dispatch","effective_rbs","source"]).uniq}}
JSON.parse(pin(joined,"9df4768914a64ab703a616ff3aa05a9b0b21ba83bad31443f65aa47701732c31")).first.fetch("rows").each do |r|
  add.call(mapping.fetch(r.fetch("key")),r.fetch("dependencies"))
end
JSON.parse(pin(factory,"356119565fa6aa9499af3bb8af00582769e6cbfe5d2fabefdbb61689e3d8bafe")).take(13).each{|x|add.call(x.fetch("id"),["factory"])}
JSON.parse(pin(edges,"f4b3a3a35d5b0841ca03cfb155fd932458965624dfe145d4c97cf3f82a35fc5a")).take(6).each{|x|add.call(x.fetch("id"),["keyword_flow"])}
pin(schema,"a9943f60f9b40c7cca427ec4b0a60cc1ff3c83c2c51d47512fc2ebfa23d30a1f")
add.call(["app/models/oauth/client.rb",3245,"create!"],["json","app/controllers/oauth/clients_controller.rb"])
JSON.parse(pin(templates,"2de03ec023e7260c9d982901168a257f4038983e8466bb9738272af28573cec8")).each{|id|add.call(id,["handler"])}
JSON.parse(pin(signed,"73623b69ed7167e0dbbe98e604a27f70c1652accd2d5aae528cecda58ae48c75")).each_with_index do |id,i|
  add.call(id,["app/models/qr_code_link.rb",i.zero? ? "history" : "direct"])
end
rows.each do |row|
  id=JSON.parse(row.fetch(:site))
  ends=spans.fetch(id)
  raise id.inspect unless ends.one?
  row[:site]=JSON.generate(id+[ends.first])
end
all=spans.flat_map{|id,ends|ends.map{|stop|JSON.generate(id+[stop])}}
missing=all-rows.map{|r|r[:site]}
a={inventory:all,entries:rows,missing:missing}
bad=[a.merge(entries:rows.drop(1)),a.merge(missing:missing+[rows.first[:site]]),
     a.merge(entries:rows+[rows.first]),a.merge(inventory:all.drop(1)),a.merge(missing:missing.drop(1)),
     a.merge(entries:[rows.first.merge(deps:[])]+rows.drop(1))]
short=lambda{|s|JSON.generate(JSON.parse(s).take(3))}
bad<<{inventory:all.map(&short),entries:rows.map{|r|r.merge(site:short.call(r[:site]))},missing:missing.map(&short)}
Dir.mkdir(out)
file="#{out}/audit.json"
File.write(file,JSON.generate([a]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [all.size,rows.size,missing.size]
p %w[history handler dispatch].map{|dep|rows.count{|x|x[:deps].include?(dep)}}
