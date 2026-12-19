require_relative "forward_catalog"
require "prism"
app,audit,rails,src,core,out=ARGV
prior=JSON.parse(pin(audit,"43f3b2495835786fb152d3d2714a67ab359d3cc3a3415cc7d3bd61bc638050d1"))
ops=JSON.parse(pin(File.join(File.dirname(audit),"sites.json"),"4c2753c4e3ba6c38485efd27190190a7565e894784505bef8c9739b7f284c40e"))
prior["rows"].each_with_index{|r,i|r["sites"]=ops.fetch(i)}
rows=prior["rows"].to_h{|r|[r["key"],r]}
missing=rows.select{|_,r|r["flags"]==["missing"]}.keys
raise unless missing.size==22
read=->(p){pin("#{app}/#{p}",prior["files"].fetch(p))}
models=%w[page section picture leaf leafable].to_h{|x|[x,read.call("app/models/#{x}.rb")]}
raise unless models.fetch("leaf").include?("positioned_within :book, association: :leaves, filter: :active")
raise unless models.fetch("page").include?("has_markdown :body")
raise unless pin("#{rails}/actiontext/lib/action_text/engine.rb","14bd54451ae14b56f90474523fdaa62b8ea735b103fa692aec08a9d577786009").include?("isolate_namespace ActionText")
engine=pin("#{src}/railties/lib/rails/engine.rb","715d6fbe48cb80281dffe001bc77b1cd82724e19a0bd88b265183487d5bad1b1")
helper=pin("#{src}/actionpack/lib/abstract_controller/helpers.rb","b502f60df54660a6f2097dfe082483b439dec5673e54461f2d01b2fc5b7ccdc0")
raise unless helper.include?("controller.send(:'\#{method}', ...)")
pin("#{src}/activesupport/lib/active_support/delegation.rb","e3fa82eb32a5036010954e5ed915cf74490d9118bea78e36a7a8a56d5cc054db")
def nodes(root)
  if String===root
    tree=Prism.parse(root)
    raise unless tree.success?
    root=tree.value
  end
  ns=[root]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
end
def scan(root)
  nodes(root).map do |n|
    case n.type
    when :yield_node,:super_node,:forwarding_super_node,:forwarding_parameter_node,
         :forwarding_arguments_node,:block_parameter_node,:def_node
      n.type.to_s
    else
      if Prism::CallNode===n && %i[block_given? iterator? binding eval class_eval instance_eval module_eval callcc].include?(n.name)
        n.name.to_s
      else
        "ordinary"
      end
    end
  end
end
generated=Hash.new{|h,k|h[k]=[]}
{"::ActionText"=>engine,"::Leaf"=>read.call("app/models/concerns/positionable.rb")}.each do |owner,code|
  nodes(code).grep(Prism::CallNode).each do |n|
    if %i[define_method redefine_method].include?(n.name) && Prism::BlockNode===n.block
      name=n.arguments.arguments.first
      next unless Prism::SymbolNode===name
      generated[[owner,name.value]]<<n.block
    elsif n.name==:class_eval && n.arguments && Prism::StringNode===n.arguments.arguments.first
      expr=n.arguments.arguments.first.unescaped
      next unless expr.start_with?("def use_relative_model_naming?")
      generated[[owner,"use_relative_model_naming?"]]<<nodes(expr).grep(Prism::DefNode).first.body
    end
  end
end
macro=nodes(read.call("lib/rails_ext/action_text_has_markdown.rb")).grep(Prism::CallNode).find{|n|n.name==:class_eval}
expanded=macro.arguments.arguments.first.parts.map do |part|
  next part.unescaped if Prism::StringNode===part
  raise unless part.slice=='#{name}'
  "body"
end.join
nodes(expanded).grep(Prism::DefNode).each{|n|generated[["::Page",n.name.to_s]]<<n.body}
edges=[]
missing.each do |key|
  owner,_,name=key
  bodies=generated.fetch([owner,name],[])
  next if bodies.empty?
  raise name unless bodies.size==(name=="table_name_prefix" ? 2 : 1)
  edges<<{label:key.join("."),setup:["ordinary"],targets:bodies.map{|n|{name:n.slice,sites:scan(n)}}}
end
raise unless edges.size==11
p edges.map{|e|e[:label]}
def target(rows,owner,name)
  r=rows.fetch([owner,"false",name])
  raise name unless r.fetch("closed")
  {name:owner+"#"+name,sites:r.fetch("sites")}
end
raise unless read.call("app/controllers/application_controller.rb").include?("include Authentication")
missing.each do |key|
  owner,_,name=key
  next unless owner.end_with?("::HelperMethods")
  actual=owner.delete_suffix("::HelperMethods")
  actual="::Authentication" if actual=="::ApplicationController"
  row=rows.fetch([actual,"false",name])
  raise unless nodes(read.call(row["file"])).grep(Prism::CallNode).any?{|n|
    n.name==:helper_method && n.arguments.arguments.grep(Prism::SymbolNode).any?{|s|s.value==name}}
  edges<<{label:key.join("."),setup:["ordinary"],targets:[target(rows,actual,name)]}
end
raise unless models["leaf"].include?("delegate :searchable_content, to: :leafable") &&
  models["leafable"].include?("TYPES = %w[ Page Section Picture ]") &&
  models["leafable"].include?("delegate :title, to: :leaf")
owners=%w[Page Section Picture]
reader=pin("#{src}/activerecord/lib/active_record/attribute_methods/read.rb","84e03683a7ee7be71e588650aef4d2d726b22ef4f4e62a52d5492429b970f393")
raise unless reader.include?('"  _read_attribute_at!(#{slot})"')
facts=JSON.parse(pin(ARGV.fetch(6),"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
model=facts["models"].find{|m|m["name"]=="Leaf"}
raise unless model["attributes"].one?{|a|a["name"]=="title" && !a["null"] && a["reads"]=="::String"}
read_sites=scan(nodes("def title; _read_attribute_at!(0); end").grep(Prism::DefNode).first.body)
owners.each do |owner|
  raise unless models[owner.downcase].include?("include Leafable")
  edges<<{label:"::#{owner}.false.title",setup:["ordinary"],targets:[{name:"API: Leaf#title",sites:read_sites}]}
end
targets=owners.map{|o|target(rows,o=="Picture" ? "::Leafable" : "::"+o,"searchable_content")}
edges<<{label:"::Leaf.false.searchable_content",setup:["ordinary"],targets:targets}
raise unless edges.map{|e|e[:label]}.sort==missing.reject{|k|k.first=="::ActionText::TagHelper"}.map{|k|k.join(".")}.sort
bad=edges.flat_map do |e|
  [e.merge(setup:["binding"]),e.merge(targets:[])]+e[:targets].each_index.map do |i|
    e.merge(targets:e[:targets].map.with_index{|t,j|i==j ? t.merge(sites:t[:sites]+["yield"]) : t})
  end
end
Dir.mkdir(out)
file="#{out}/edges.json"
File.write(file,JSON.generate(edges+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ForwardFrame.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*edges.size+[false]*bad.size
p [rows.values.count{|r|r["closed"]},edges.size,bad.size]
