require "json"
require "digest"
require "prism"
require "rbs"
root,full,dir,base,out=ARGV
raise unless Digest::SHA256.file(full+"/facts.json").hexdigest=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
facts=JSON.parse(File.read(full+"/facts.json"))
pins={"enum"=>"d7752d205d3d58cecb99ec8f9126661a3cf9228791aa071a2bf5af5b7f5bc74c",
  "hash_with_indifferent_access"=>"36fed046ed8198d8d2c0209fc7e2fd7cc9fde6fbcd3209f1ab395b886f61b7f2"}
pins.each{|file,h|raise unless Digest::SHA256.file(dir+"/"+file+".rb").hexdigest==h}
Dir.mkdir(out)
hold=ENV.fetch("HOLD","").split(",")
rows=[]
%w[Access.levels Account.outside_apps Book.themes Edit.actions Leaf.statuses User.roles].each do |target|
  owner,name=target.split(".")
  m=facts["models"].find{|x|x["name"]==owner}
  generated=m["generated_methods"].select{|x|x["name"]==name && x["singleton"]}
  raise unless generated.one? && generated.first.values_at("parameters","visibility")==[[],"public"]
  file=owner=="User" ? "app/models/user/role.rb" : m.fetch("path")
  src=File.binread(root+"/"+file)
  raise unless Digest::SHA256.hexdigest(src)==facts["inputs"]["files"].fetch(file)
  ast=Prism.parse(src)
  raise unless ast.success?
  nodes=[]
  ast.value.breadth_first_search{|n|nodes<<n if Prism::CallNode===n && n.name==:enum && !n.receiver;false}
  raise unless nodes.one?
  key,values=nodes.first.arguments.arguments
  raise unless Prism::SymbolNode===key && (key.unescaped==name || [key.unescaped+"s",key.unescaped+"es"].include?(name))
  values=values.receiver if Prism::CallNode===values && values.name==:index_by
  raise unless Prism::ArrayNode===values && values.elements.all?{|a|Prism::StringNode===a || Prism::SymbolNode===a}
  path="/"+owner.downcase+".rbs"
  source=File.read(base+path)
  deps=["enum_factory",target+".lookup"]
  count=0
  current=nil
  source=source.lines.map do |line|
    current=$1 if line.match(/^class ::(\S+)/)
    direct=line.start_with?("  def self.#{name}: ")
    forward=line.start_with?("  %a{forwards_to: ::#{target}} def #{name}: ")
    next line unless direct || forward
    raise unless direct ? current==owner : current.start_with?(owner+"::ActiveRecord_")
    requires=forward ? deps+[current+"."+name+".forward"] : deps
    type=requires.intersect?(hold) ? "untyped" : "::ActiveSupport::HashWithIndifferentAccess"
    rows<<{target:,current:,requires:,type:,file:,offset:nodes.first.location.start_offset}
    count+=1
    raise line unless line.end_with?(" -> untyped\n")
    line.sub(/ -> untyped$/," -> "+type)
  end.join
  raise unless count==3
  RBS::Parser.parse_signature(source)
  File.write(out+path,source)
end
sites=[]
facts.fetch("templates").each do |t|
  code=t["code"]
  next unless code&.include?("Book.themes")
  tree=Prism.parse(code)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    next false unless Prism::CallNode===n && n.name==:each && n.receiver&.slice=="Book.themes.keys"
    raise unless n.block.is_a?(Prism::BlockNode) && n.block.parameters.parameters.requireds.one?
    map=rows.find{|r|r[:current]=="Book" && r[:target]=="Book.themes"}
    keys=map.fetch(:requires)+%w[Book.themes.completed standard_index_by string_labels unmodified_map hash_keys]
    yielded=keys+%w[array_each no_alias_write]
    sites<<{path:t["path"],span:[n.location.start_offset,n.location.end_offset],
      receiver:map[:type],key_dependencies:keys,yield_dependencies:yielded,
      keys:keys.intersect?(hold) ? nil : "::Array[::String]",
      block_input:yielded.intersect?(hold) ? nil : "::String"}
    false
  end
end
raise unless sites.one?
File.write(out+".json",JSON.pretty_generate({pins:,rows:,hold:,sites:,verified:false,rename:false,
  boot:Digest::SHA256.file(full+"/facts.json").hexdigest,
  assumptions:"reviewed inflections and inclusion, ordinary enum macro, exact owner and annotated forward lookup"}))
