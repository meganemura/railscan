require_relative "mint_replay"
require "prism"
require "ripper"
require "open3"
root=File.expand_path(ARGV.fetch(0))
$LOAD_PATH.unshift("#{root}/rack-3.2.9/lib")
file="lib/rack/builder.rb"
source=pin("#{root}/rack-3.2.9/#{file}","f0e8f7d2dd77011fdc6a35c1368ad3912402877afa264bc057b8ee0cc08a588b")
data=pin("#{root}/selected.tsv","e370ffedd7cde0ff473a42808e4f61e688cf5afd38f830a025cd186dddf2c0ff")
rows=data.lines.map{|l|l.chomp.split("\t")}.select{|_,_,loc,_|loc.start_with?(file+":")}
tree=Prism.parse(source)
raise unless tree.success?
%w[map run use to_app].each do |name|
  site="::Rack::Builder##{name}"
  row=rows.find{|r|r.first==site}
  node=tree.value.breadth_first_search{|n|n.is_a?(Prism::DefNode) && n.name.to_s==name}
  raise unless node && !node.receiver && row[2]=="#{file}:#{node.location.start_line}"
  tail=node.body.body.last
  other=Ripper.sexp(node.slice).dig(1,0,3,1).last
  expected=name=="to_app" ? ["LocalVariableRead","app","::Rack::URLMap"] : ["Nil","nil","nil"]
  raise unless [row[3],tail.slice,RBS::Parser.parse_type(row[1]).to_s]==expected
  raise unless other.first==:var_ref && other[1][1]==tail.slice
end
require "rack"
raise unless Rack.release=="3.2.9"
app=->(_env){[200,{},[]]}
plain=Rack::Builder.new
raise unless plain.run(app).nil? && plain.to_app.equal?(app)
mapped=Rack::Builder.new
raise unless mapped.map("/"){run app}.nil? && mapped.to_app.is_a?(Rack::URLMap)
wrapper=Class.new do
  def initialize(app) = @app=app
  def call(env) = @app.call(env)
end
wrapped=Rack::Builder.new
raise unless wrapped.use(wrapper).nil?
wrapped.map("/"){run app}
raise unless wrapped.to_app.instance_of?(wrapper)
raise unless Rack::Builder.instance_method(:to_app).source_location==["#{root}/rack-3.2.9/#{file}",270]
puts "three nil tails; plain Proc, mapped URLMap, wrapped replacement"
