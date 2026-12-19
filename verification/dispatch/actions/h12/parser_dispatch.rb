require "digest"
require "prism"
require "json"
require "rbs"
base,out,lib=ARGV
pins={
  "parslet.rb"=>"b272b79bd151a34842d3c8218e5f4330558745ffee24755254505572d10735e2",
  "parslet/parser.rb"=>"41b3cb61a503ba935516b269e66a154dd8104e4afbaab1fd0eff9cc4e1c2ae9c",
  "parslet/atoms/entity.rb"=>"bf1f548821c87216fc21718923e93af7d9dee3e974e02ec56f86a795404321a6"
}
pins.each{|path,h|raise path unless Digest::SHA256.file("#{lib}/#{path}").hexdigest==h}
source="app/models/search_parser.rb"
pins[source]=Digest::SHA256.file("#{out}/#{source}").hexdigest
raise unless pins[source]=="41776fcfc7dc278a3aa6498b2a02c78c45afebc5b7ca8f46edf84f95af1f0b2e"
$LOAD_PATH.unshift(File.expand_path(lib))
require File.expand_path("#{out}/#{source}")
klass=Prism.parse_file("#{out}/#{source}").value.statements.body.last
obj=SearchParser.new
held=ENV.fetch("HOLD","").split(",")
file="sig/sigfactory/search_parser.rbs"
sig=File.read("#{base}/#{file}")
rows=klass.body.body.map do |node|
  raise unless Prism::CallNode===node && %i[rule root].include?(node.name)
  target=node.arguments.arguments.first.unescaped
  name=node.name==:root ? "root" : target
  method=obj.method(name)
  path,line=method.source_location
  raise unless method.owner==SearchParser && File.identical?(path,"#{lib}/"+(name=="root" ? "parslet/parser.rb" : "parslet.rb"))
  value=method.call
  raise unless value.instance_of?(Parslet::Atoms::Entity) && value.equal?(method.call) && value.equal?(obj.public_send(target))
  deps=["rule:#{target}","sealed_cache","entity_new","stable_lookup"]
  deps<<"root_send" if name=="root"
  active=(deps&held).empty?
  old="def #{name}: () ?{ (?) -> untyped } -> untyped"
  raise unless sig.scan(old).one?
  sig=sig.sub(old,old.delete_suffix("untyped")+"::Parslet::Atoms::Entity") if active
  {name:,target:,site:node.location.start_line,line:,deps:,active:}
end
raise unless rows.map{|r|r[:name]}.sort==SearchParser.instance_methods(false).map(&:to_s).sort
obj.instance_variable_get(:@rules)[:expression]=42
raise unless obj.root==42
extra=rows.any?{|r|r[:active]} ? "class ::Parslet::Atoms::Entity < ::Parslet::Atoms::Base\nend\n" : ""
RBS::Parser.parse_signature(extra+sig)
File.write("#{out}/sig/parser_entity.rbs",extra)
File.write("#{out}/#{file}",sig)
File.write("#{out}/parser-proof.json",JSON.pretty_generate({pins:,held:,rows:,verified:false}))
p rows.reject{|r|r[:active]}.map{|r|r[:name]}
