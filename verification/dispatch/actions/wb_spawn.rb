require "json"
require "digest"
root,input,out,*names=ARGV
raise unless names.any? && names.uniq==names && (names-%w[limit distinct]).empty?
pins={
  File.join(root,"query_methods.rb")=>"dee0dca68aa89473e762cfe259c92da9a0b187308cdd80b8f29f09ed8e95248e",
  File.join(root,"spawn_methods.rb")=>"3639dd5a658ed5790a867a8557e5eb86b8c311bba11420a72680e56ab487e743",
  input=>"66a7afe900bf4ee77e9e1ad14b04d9ef60f506096a1847bb873e250f1a6accc1"
}
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
rbs=File.read(input)
rules=names.map do |name|
  pattern=/^  def #{name}: .* -> untyped$/
  raise unless rbs.scan(pattern).one?
  rbs.sub!(pattern){|s|s.sub(/untyped$/,"::ActiveRecord::Relation")}
  {owner:"::ActiveRecord::QueryMethods",name:name,depends:["standard relation receiver","spawn via model.all or clone returns relation","#{name}! returns spawned self","stable lookup, scope and model identity"],normal:"::ActiveRecord::Relation"}
end
File.write(out,rbs)
File.write(out+".json",JSON.generate({pins:pins,rules:rules,verified:false,rename:false}))
