require_relative "forward_catalog"
require "prism"
app,facts,base,batches,core,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
old=JSON.parse(pin(batches,"e1f3662e4b4d9e83918e23f8400bb9c7a3282f1a77d51f017f7814b909ca56b8")).first["inventory"].map{|e|JSON.parse(e["id"])}
classes=f["models"].map{|x|x["name"]}
sources=Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.map{|p|[p.delete_prefix(app+"/"),File.binread(p)]}
sources+=f["templates"].filter_map{|t|[t["path"],"def render_template\n"+t["code"]+"\nend"] if t["code"]}
rows=[]
other=[]
sources.each do |path,text|
  tree=Prism.parse(text)
  raise path unless tree.success?
  nodes=[tree.value]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  nodes.grep(Prism::CallNode).each do |n|
    next unless %i[new create create!].include?(n.name)
    owner=n.receiver&.slice&.delete_prefix("::")
    key=[path,n.location.start_line,n.name.to_s,owner]
    unless classes.include?(owner)
      other<<[path,n.location.start_offset,n.name]
      next
    end
    args=n.arguments&.arguments||[]
    fields=if args.empty?
      []
    elsif args.one? && Prism::KeywordHashNode===args.first
      args.first.elements.map do |e|
        raise unless Prism::AssocNode===e && Prism::SymbolNode===e.key
        tag={string_node:"::String",nil_node:"nil"}.fetch(e.value.type,"unknown")
        {key:e.key.unescaped,atom:tag}
      end
    else
      [{key:"unknown",atom:"unknown"}]
    end
    rows<<[key,fields]
  end
end
raise unless rows.size==56 && other.size==84 && rows.map(&:first).uniq.size==56 && (old-rows.map(&:first)).empty?
Dir.mkdir(out)
File.write("#{out}/inventory.json",JSON.generate([rows,other]))
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
pin("#{app}/lib/rails_ext/action_text_has_markdown.rb","98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc")
pin("#{app}/app/models/page.rb","4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde")
file="#{out}/sig/page.rbs"
text=pin(file,"1019543bada8fc400b0d9a434952ead4e5cda9673c7f32f44347254b1337f57e")
raise unless text.scan("?body: untyped").size==28
File.write(file,text.gsub("?body: untyped","?body: ::String"))
b,map=builder(out)
{"::Page"=>"body=","::ActionText::Markdown"=>"content="}.each do |owner,name|
  m=b.build_instance(map.fetch(owner)).methods.fetch(name.to_sym)
  expected=name=="body=" ? "[Value] (Value content) ?{ (?) -> untyped } -> Value" : "(::String) -> ::String"
  raise unless m.accessibility==:public && m.method_types.map(&:to_s)==[expected]
end
extra=rows.reject{|key,_|old.include?(key)}
tests=extra.map do |key,fields|
  owner="::"+key.last
  m=b.build_singleton(map.fetch(owner)).methods.fetch(key[2].to_sym)
  raise key.inspect unless bound(m,owner)
  matches=m.method_types.select{|t|t.type.required_positionals.empty? && t.type.required_keywords.empty? && !t.type.optional_keywords.empty? && !t.block&.required}
  raise key.inspect unless matches.one?
  slots=matches.first.type.optional_keywords.map do |k,v|
    ty=v.type
    atoms=RBS::Types::Optional===ty ? [ty.type.to_s,"nil"] : [ty.to_s]
    {key:k,atoms:atoms}
  end
  {id:key,args:fields,slots:slots}
end
before=tests.map{|r|r[:id].last=="Page" ? r.merge(slots:r[:slots].reject{|s|s[:key]==:body}) : r}
path="#{out}/tests.json"
File.write(path,JSON.generate(before+tests))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ModelKeywords.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last).each_slice(33).to_a
p flags.map{|xs|xs.count(true)}
raise unless flags.map{|xs|xs.count(true)}==[16,26]
File.write("#{out}/accepted.json",JSON.generate(flags))
p tests.zip(flags.last).reject{|_,v|v}.map{|r,_|r[:id].first}
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
