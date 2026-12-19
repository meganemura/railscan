require_relative "forward_catalog"
require "prism"
app,facts,contracts,out=ARGV
templates=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["templates"]
cs=JSON.parse(pin(contracts,"9dda6ddfa8c64958a7b84f6426ab83e2ce205421a15ab007cb70b044c46a01dc")).first(107)
by=cs.group_by{|c|c["key"]["label"].to_sym}
files=Dir.glob("#{app}/{app,lib,test}/**/*.rb").sort.to_h{|p|[p.delete_prefix(app+"/"),File.binread(p)]}
sources=templates.filter_map{|t|[t["path"],"def render_template\n"+t["code"]+"\nend"] if t["code"]}
hits=[]
model=[]
unknown=0
(files.to_a+sources).each do |path,text|
  tree=Prism.parse(text)
  raise path unless tree.success?
  nodes=[tree.value]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  nodes.grep(Prism::CallNode).each do |n|
    label=n.name
    if %i[send public_send __send__].include?(label)
      arg=n.arguments&.arguments&.first
      unless Prism::StringNode===arg || Prism::SymbolNode===arg
        unknown+=1
        next
      end
      label=arg.unescaped.to_sym
    end
    if by.key?(label)
      rivals=nodes.grep(Prism::DefNode).select{|x|x.name==label}
      hits<<[path,n.location.start_line,label,n.receiver&.slice,rivals.map{|x|x.location.start_line},
             by[label].map{|c|c["key"]["owner"]}]
    end
    if %i[new create create!].include?(label) && n.receiver &&
        cs.any?{|c|c["domain"]==["::"+n.receiver.slice]}
      next unless n.name==label
      args=n.arguments&.arguments||[]
      values=args.empty? ? [] : nil
      if args.one? && Prism::KeywordHashNode===args.first
        values=args.first.elements.map do |e|
          raise unless Prism::AssocNode===e && Prism::SymbolNode===e.key
          v=e.value
          atom=case v
          when Prism::StringNode then "::String"
          when Prism::TrueNode,Prism::FalseNode then "bool"
          when Prism::SymbolNode then v.unescaped.to_sym.inspect
          else "unknown"
          end
          {key:e.key.unescaped,atom:atom}
        end
      end
      model<<[path,n.location.start_line,label,n.receiver.slice,values]
    end
  end
end
p [files.size,sources.size,hits,unknown,model.size]
Dir.mkdir(out)
File.write("#{out}/calls.json",JSON.generate({files:files.transform_values{|s|Digest::SHA256.hexdigest(s)},hits:hits,unknown:unknown,model:model}))
input,core=ARGV.drop(4)
entries=JSON.parse(pin(input,"d8203a3a4cf50a144ecc246f66852d3cead48eb65af4ba6a9dbb81abf63c5cc0")).first(105)
tests=model.map do |p,l,n,k,args|
  e=entries.find{|x|x["owner"]=="::"+k}
  {site:[p,l,n,k],args:args||[{key:"unknown",atom:"unknown"}],evidence:e}
end
path="#{out}/tests.json"
File.write(path,JSON.generate(tests))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ClosedInput.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last)
p [flags.count(true),model.zip(flags).select{|x,v|v}.map{|x,v|x.first.split("/").first}.tally]
raise unless flags.size==23 && flags.count(true)==15 && hits.size==3 && unknown==7
File.write("#{out}/accepted.json",JSON.generate(flags))
