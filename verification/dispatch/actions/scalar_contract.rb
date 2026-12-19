require "action_controller"
require "json"

api=ActionController::Parameters
types=api::PERMITTED_SCALAR_TYPES
raise unless types.all? { Class===_1 && _1.name }
probes=[false,0,"",nil,["x"],{nested:1}].map do |value|
  p=api.new(q:value,extra:2).permit(:q)
  raise if p.key?(:extra)
  [value,p.key?(:q),p[:q]]
end
raise unless probes.map { _1[1] }==[true,true,true,true,false,false]
File.write(ARGV.fetch(0),JSON.pretty_generate({types:types.map(&:name),version:ActionPack.version.to_s,probes:}))
