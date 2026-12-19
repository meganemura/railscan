require_relative "gem_keys"
versions={ruby:"r",rbs:"b",core:"c",stdlib:"s",sigfactory:"t"}
node={name:"lib",version:"1",tree:"src",rbs:"result",deps:[]}
a={site:"a",context:"one",target:"X#f",arguments:"String",evidence:"proof",checked:true}
b=a.merge(site:"b")
scope={lock:"lock",closure:"inventory",calls:[a,b],complete:true}
keys=lambda do |s|
  GemKeys.keys({"lib"=>node.merge(app:s),"use"=>node.merge(name:"use",deps:["lib"]),"general"=>node},versions)
end
original=keys.call(scope)
raise unless original==keys.call(scope.merge(calls:[b,a]))
[scope.merge(lock:"v2"),scope.merge(closure:"changed"),scope.merge(calls:[a]),
 scope.merge(calls:[a,b,a.merge(site:"c")]),
 *%i[site context target arguments evidence].map{|k|scope.merge(calls:[a.merge(k=>"other"),b])}].each do |s|
  now=keys.call(s)
  raise unless now.keys.select{|k|now[k]!=original[k]}==%w[lib use]
end
[scope.merge(complete:false),scope.merge(calls:[]),scope.merge(calls:[a,a]),
 scope.merge(calls:[a.merge(checked:false)]),scope.merge(calls:[a.merge(arguments:"")])].each do |s|
  begin
    keys.call(s)
  rescue RuntimeError
    next
  end
  raise "accepted invalid inventory"
end
puts "9 changes, 5 holds, order invariant"
