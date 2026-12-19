require_relative "forward_catalog"
require "prism"
facts,packets,base,core,out=ARGV
templates=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
trials=JSON.parse(pin(packets,"489121448c1f219016200a156164c5cbcfe7492d73bb1eaba72fb817944b772d")).each_slice(26).to_a
pin("#{base}/certificate.json","af64b9b6989591357a2cc1f49f3047266be4bec0ed4069e73f2a8c64d61ddd34")
owner="::ActionView::Helpers::FormBuilder"
sites=[]
roots=[]
templates.each do |t|
  next unless code=t["code"]
  tree=Prism.parse("def render_template\n"+code+"\nend")
  raise unless tree.success?
  allowed=[]
  walk=lambda do |n,root|
    if Prism::CallNode===n && %i[form_with leafable_edit_form].include?(n.name) && n.block&.parameters
      raise n.slice unless !root && !n.receiver && n.block.parameters.slice.delete(" ")=="|form|"
      args=n.arguments.arguments.dup
      args.shift if n.name==:leafable_edit_form
      raise n.slice unless args.all?{|a|Prism::KeywordHashNode===a && a.elements.all?{|e|
        Prism::AssocNode===e && Prism::SymbolNode===e.key && e.key.unescaped!="builder"}}
      source=[t.fetch("path"),n.location.start_offset,n.name.to_s]
      roots << source
      allowed << n.block.parameters.parameters.requireds.fetch(0).location.start_offset
      n.compact_child_nodes.each{|k|walk.call(k,k.equal?(n.block) ? source : nil)}
      next
    end
    if n.respond_to?(:name) && n.name==:form && !(Prism::LocalVariableReadNode===n ||
        (Prism::RequiredParameterNode===n && root && allowed.include?(n.location.start_offset)))
      raise n.inspect
    end
    if Prism::CallNode===n && n.receiver&.slice=="form"
      raise n.slice unless root && Prism::LocalVariableReadNode===n.receiver
      sites << [root,n.location.start_offset,n.name.to_s]
    end
    n.compact_child_nodes.each{|k|walk.call(k,root)}
  end
  walk.call(tree.value,nil)
end
p [roots.size,sites.size,sites.map(&:last).tally]
raise unless roots.uniq.size==20 && sites.uniq.size==46
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
file="#{out}/sig/action_view/helpers/form_builder.rbs"
src=pin(file,"a0a3f5bc9c178bf3c2d31d6c7246db75c3094c50420ff7dc4b30576b026d934d")
names=sites.map(&:last).uniq
(names-["markdown_area"]).each do |name|
  raise name unless src.sub!(/^(  def #{name}: .+ -> )untyped$/,'\1::String')
end
File.binwrite(file,src)
b,map=builder(out)
methods=b.build_instance(map.fetch(owner)).methods
returns=names.to_h do |name|
  m=methods.fetch(name.to_sym)
  raise name unless bound(m,owner) && m.method_types.one?
  raise name unless m.defs.all?{|d|File.identical?(d.member.location.buffer.name,file)}
  [name,m.method_types.first.type.return_type.to_s]
end
uses=trials.each_with_index.flat_map do |ps,mask|
  sites.map do |(path,start,method),offset,name|
    helper=nil
    if method=="leafable_edit_form"
      hits=ps.select{|p|p.fetch("caller").values_at("path","offset","method")==[path,start,method]}
      raise path unless hits.one?
      helper=hits.first
    end
    {path:path,start:start,offset:offset,helper:helper,standard:mask[2]==1,
     stable:true,owner:owner,name:name,result:returns.fetch(name)}
  end
end
full=uses.last(46)
uses+=full.map{|u|u[:helper] ? u.merge(helper:u[:helper].merge("lookup"=>u[:helper]["lookup"].merge("contexts"=>[]))) : u}
uses+=full.map{|u|u[:helper] ? u : u.merge(standard:false)}
bad=full.flat_map{|u|[u.merge(stable:false),u.merge(owner:"Other"),u.merge(result:"Integer"),u.merge(name:"other")]}
path="#{out}/uses.json"
File.write(path,JSON.generate(uses+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/FormUse.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last)
raise unless flags.length==uses.size+bad.size && flags.last(bad.size).none?
scores=flags.first(uses.size).each_slice(46).map{|a|a.count(true)}
p scores
raise unless scores==[0,0,0,0,46,46,46,46,40,6]
File.write("#{out}/checked.json",JSON.generate(flags))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
