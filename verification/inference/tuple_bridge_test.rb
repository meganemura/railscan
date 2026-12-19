require_relative "tuple_bridge"
require "active_support/all"
def relay(pair)
  first, second = pair
  first
end
[nil,""," ", "ok"].each do |v|
  raise unless relay([v.presence,Object.new]) == (v == "ok" ? v : nil)
end
pair = ["ok",Object.new]
pair[0] = 42
raise unless relay(pair) == 42
def shape(body, suffix = "")
  tree = Prism.parse("def source; pair = [value.presence, other]; #{body}; forward(pair) #{suffix}; end; def forward(pair); a,b=pair; sink(a); end")
  raise unless tree.success?
  fns = tree.value.statements.body
  calls = TupleBridge.nodes(tree.value).grep(Prism::CallNode).select { [:forward,:sink,:presence].include?(_1.name) }
  rows = calls.map do |c|
    l = c.location
    decl = c.name == :presence ? "::Object#presence" : "::Probe.#{c.name}"
    {"method_name"=>c.name.to_s,"start"=>{"line"=>l.start_line,"column"=>l.start_character_column},
     "end"=>{"line"=>l.end_line,"column"=>l.end_character_column},"kind"=>"typed","method_decls"=>[decl],"receiver_type"=>"::String"}
  end
  index = {"test"=>rows.group_by { _1.values_at("method_name","start","end") }}
  TupleBridge.route(fns,fns.last,"Probe","test",[index,index])
end
raise unless shape("").first[:index] == 0
raise if shape("pair[0] = 42") || shape("pair = other") || shape("forward(pair)")
raise if shape("alias_pair = pair; alias_pair[0] = 1") || shape("store(pair)") || shape("hold = [pair]")
raise unless shape("old == pair").first[:checks].one?
raise if shape("", "unless stash(pair)")
raise unless shape("", "unless old == pair").first[:checks].one?
puts "tuple bridge OK"

require "tmpdir"
Dir.mktmpdir do |root|
  File.write("#{root}/source.rb", "sink(pair)")
  hit = {key:["sink",{"line"=>1,"column"=>0}]}
  sites,sha = TupleBridge.audit(root)
  raise unless TupleBridge.unique?(sites,"source.rb",hit)
  ["self.sink(pair)", "target.send(:sink, pair)", "target.method('sink')", "sink(other)"].each do |expr|
    File.write("#{root}/extra.rb", expr)
    extra,digest = TupleBridge.audit(root)
    raise if digest == sha || TupleBridge.unique?(extra,"source.rb",hit)
  end
  File.write("#{root}/extra.rb", "Other.sink(pair)")
  File.write("#{root}/view.erb", "<%= sink(other) %>")
  raise if TupleBridge.unique?(TupleBridge.audit(root).first,"source.rb",hit)
end
