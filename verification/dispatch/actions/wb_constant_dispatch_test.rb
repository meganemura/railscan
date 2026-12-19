require "json"
require "active_support/inflector"
base,out,held,one=ARGV
[held,one].each{|dir|raise unless system("diff","-qr",base,dir)}
proof=JSON.parse(File.read(out+".json"))
raise unless proof["edges"].map(&:last).tally=={"module"=>1,"class"=>3}
ActiveSupport::Inflector.inflections(:en){|i|i.irregular("leaf","leaves")}
proof["edges"].each do |host,_,target,_|
  raise unless ActiveSupport::Inflector.singularize(host.delete_suffix("Controller"))==target
end
# Dynamic lookup is sensitive to a same-name rebind.
container=Module.new
before=container.const_set(:Result,Module.new)
container.send(:remove_const,:Result)
after=container.const_set(:Result,Class.new)
raise if before.equal?(after) || before.is_a?(Class)
