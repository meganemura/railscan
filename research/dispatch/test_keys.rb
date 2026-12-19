require "tmpdir"
require_relative "gem_keys"
v = {ruby:RUBY_DESCRIPTION,rbs:"1",core:"c",stdlib:"s",sigfactory:"t"}
Dir.mktmpdir do |root|
  src = "class GemKeyDemo\n def a; 1; end\n def b; 2; end\nend\n"
  file = root+"/demo.rb"
  File.write(file,src)
  load file
  leaf = {name:"base",version:"1",tree:GemKeys.tree({"demo.rb"=>src}),rbs:"d1",deps:[]}
  g = {"base"=>leaf,"mid"=>leaf.merge(name:"mid",deps:["base"]),
       "top"=>leaf.merge(name:"top",deps:["mid"]),"other"=>leaf.merge(name:"other")}
  before = GemKeys.keys(g,v)
  leaf[:rbs]="d2"
  changed = GemKeys.keys(g,v)
  raise unless g.keys.select { |k| before[k]!=changed[k] }==%w[mid top]
  leaf[:tree]=GemKeys.tree({"demo.rb"=>src.sub("1","3")})
  raise unless (g.keys.select { |k| changed[k]!=GemKeys.keys(g,v)[k] })==%w[base mid top]
  v.each_key { |k| raise if GemKeys.keys(g,v.merge(k=>"new")).values.intersect?(GemKeys.keys(g,v).values) }
  methods = Sigfactory::Bodies.of(src)
  expected = methods.to_h { |m| ["base demo.rb "+m.key,m.digest] }
  asked = [{"gem"=>"base","path"=>"demo.rb","keys"=>methods.map(&:key)}]
  specs = {"base"=>Struct.new(:full_gem_path,:version).new(root,"1")}
  read = -> { GemKeys.inspect_run(asked,root,specs,expected) }
  a,b = expected.keys
  p read.call
  raise unless read.call.values==[:active,:active]
  seen={}
  TracePoint.new(:call) { |t| (seen[t.path] ||= {})[t.lineno]=true if t.path==file }.enable { GemKeyDemo.new.a }
  lock=expected.transform_values { |d| {"reviewed"=>{d=>true}} }
  part=RunEvidence.part(seen,lock:,roots:[[root+"/","base"]],reached:expected)
  raise unless GemKeys.witnessed(read.call,expected,[part])==[a]
  raise unless GemKeys.witnessed(read.call,expected,[part,part.merge("methods"=>{a=>"different"})]).empty?
  GemKeyDemo.class_eval { def a; 9; end }
  states = read.call
  p states
  raise unless states[a].first==["displaced"] && states[a][1]=="displaced" && states[b]==:active
  proofs={"mid"=>[[a]],"top"=>[["mid"]],"kept"=>[[a],[b]],"loop"=>[["loop"]]}
  raise unless GemKeys.supported(states,proofs)==[b,"kept"].sort
  GemKeyDemo.prepend(Module.new { def b; 8; end })
  raise unless GemKeys.supported(read.call,proofs).empty?
end
puts "ok"
