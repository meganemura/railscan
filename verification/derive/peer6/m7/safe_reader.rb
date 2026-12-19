require_relative "mint_replay"
require "open3"
execution,app,sig,file=ARGV
require File.expand_path("witness",execution)
bytes=pin("#{app}/app/models/oauth/access_token.rb","697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef")
owner="Oauth::AccessToken"
defs=[]
Inventory.walk(Prism.parse(bytes).value){|d,o,s|defs<<d if !s && o==owner && d.name==:client}
raise unless defs.one? && !defs.first.parameters
pair=JSON.parse(JSON.generate(Witness.pair(defs.first,Digest::SHA256.hexdigest(bytes))))
outer=pair.dig("src","group","term","message")
inner=outer.fetch("receiver").fetch("message")
raise unless outer["safe"]==true && inner["safe"]==false && inner["receiver"]=="selfRef"
raise unless inner["site"].end_with?(":refresh_token:0") && outer["site"].end_with?(":client:1")
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname(sig))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
names=env.class_decls.keys.to_h{|n|[n.to_s,n]}
optional=lambda do |o,key|
  m=builder.build_instance(names.fetch(o)).methods.fetch(key)
  p [o,key,m.defined_in.to_s,m.public?,m.method_types.map(&:to_s)]
  provider=(o=="::Oauth::RefreshToken" && key==:client) ? o+"::_Record" : o
  raise unless m.public? && m.defined_in.to_s==provider && m.method_types.one?
  raise unless m.defs.all?{|td|td.defined_in.to_s==provider}
  mt=m.method_types.first
  raise unless mt.to_s.start_with?("() ")
  t=mt.type.return_type
  case t
  when RBS::Types::Optional
    t=t.type
  when RBS::Types::Union
    raise unless t.types.size==2 && t.types.last.to_s=="nil"
    t=t.types.first
  else raise t.to_s
  end
  raise unless RBS::Types::ClassInstance===t && t.args.empty?
  t.name.to_s
end
a="::#{owner}"
b="::Oauth::RefreshToken"
e={ir:pair["ir"],a:inner["site"],b:outer["site"],middle:optional.call(a,:refresh_token),owner:b,
   finalType:optional.call(b,:client),declared:optional.call(a,:client),nullable:true}
File.write(file,JSON.pretty_generate([e,e.merge(nullable:false),e.merge(owner:a),e.merge(declared:b),e.merge(a:e[:b])]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"SafeReader.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false,false,false]
