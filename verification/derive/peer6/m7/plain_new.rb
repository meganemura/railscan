require_relative "forward_catalog"
require "prism"
app,root,partition,out=ARGV
a=JSON.parse(pin(partition,"9b34e76e78592b1d0667fd940c8ceab62b5c5eaa450add78b9bc01e5eab15b32")).first
b,map=builder(root)
classes={"HtmlScrubber"=>"::HtmlScrubber","StringIO"=>"::StringIO",
  "FakeHttp"=>"::ClientMetadataDocumentTestHelper::FakeHttp"}
aliases=JSON.parse(pin("#{root}/resolved.json","0c58dcb073aa204631f2c3bb8f545c1d9e7bb8492c2b821b80893615444b95df"))
classes.merge!(aliases.transform_keys{|k|k.delete_prefix("::")})
sites=[]
rows=a["missing"].filter_map do |id|
  path,start,selector,stop=JSON.parse(id)
  next unless selector=="new" && path.end_with?(".rb")
  src=File.binread("#{app}/#{path}")
  owner=classes[src.byteslice(start...stop).delete_suffix(".new")]
  next unless owner
  tree=Prism.parse(src)
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  n=ns.grep(Prism::CallNode).find{|x|x.location.start_offset==start && x.location.end_offset==stop}
  raise unless n && n.name==:new && !n.arguments && !n.block && classes[n.receiver.slice]==owner
  if n.receiver.slice=="FakeHttp"
    raise unless path=="test/test_helpers/client_metadata_document_test_helper.rb" &&
      tree.value.statements.body.first.constant_path.slice=="ClientMetadataDocumentTestHelper"
  end
  m=b.build_singleton(map.fetch(owner)).methods.fetch(:new)
  if owner=="::Rails::HTML4::FullSanitizer"
    raise unless bound(m,"::BasicObject")
    init=b.build_instance(map.fetch(owner)).methods.fetch(:initialize)
    raise unless init.defined_in.to_s=="::BasicObject" && init.accessibility==:private
  else
    raise unless bound(m,owner)
  end
  results=m.method_types.filter_map do |o|
    t=o.type
    next if t.required_positionals.any? || t.trailing_positionals.any? || t.required_keywords.any? || o.block&.required
    t.return_type.to_s
  end
  sites<<{site:id,deps:[path,"owner:"+owner.delete_prefix("::"),"source","dispatch","effective_rbs",
    Digest::SHA256.hexdigest(src)]}
  {owner:owner,results:results}
end
raise unless rows.size==7
Dir.mkdir(out)
data="#{out}/rows.json"
bad=rows.flat_map{|r|[r.merge(results:[]),r.merge(results:r[:results]+["nil"])]}
File.write(data,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/PlainNew.lean",data)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*7+[false]*14
a["entries"].concat(sites)
a["missing"]-=sites.map{|x|x[:site]}
file="#{out}/partition.json"
File.write(file,JSON.generate([a]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [a["entries"].size,a["missing"].size]
