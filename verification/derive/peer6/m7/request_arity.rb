require "action_controller"
require "action_dispatch"
require "rbs"
require "digest"
k=ActionDispatch::Request
m=k.public_instance_method(:method)
path,line=m.source_location
raise unless m.owner==k && line==217 && m.super_method.owner==Kernel &&
  Digest::SHA256.file(path).hexdigest=="c0d20583a279b6c95aa011e0dab84125c498fe9b57b2745dffc9bf622f9c672c"
[nil,false,"GET","POST"].product([nil,"PATCH"]).each do |req,override|
  env={"REQUEST_METHOD"=>req,"rack.methodoverride.original_method"=>override}
  r=k.new(env)
  raise unless r.method==(override || req)
  env["REQUEST_METHOD"]="DELETE"
  env.delete("rack.methodoverride.original_method")
  raise unless r.method==(override || req || "DELETE")
  [:xhr?,"xhr?"].each do |arg|
    method=r.method(arg)
    raise unless Method===method && method.receiver.equal?(r) && method.name==:xhr?
  end
end
raise unless k.new({}).method.nil?
decl=RBS::Parser.parse_signature(File.read(ARGV.fetch(0))).last.last
raise unless decl.name.to_s=="::ActionDispatch::Request" && decl.members.one?
member=decl.members.first
raise unless member.name==:method && member.kind==:instance &&
  member.overloads.map{|o|o.method_type.to_s}==["() -> ::String","(::String | ::Symbol) -> ::Method"]
