require "prism"
require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
calls=JSON.parse(File.read("#{root}/replay177.json"))["files"].flat_map{|f|Array(f["calls"]).map{|c|[f["path"],c]}}
file="app/models/story.rb"
src=File.read("#{root}/#{file}")
tree=Prism.parse(src)
raise if tree.failure?
base=File.read("tmp/pre179.rbs")
body=base.dup
rows=[]
walk=lambda do |n,method,blocks|
  method=n if Prism::DefNode===n
  if Prism::CallNode===n && n.receiver&.slice=="ModNote" && n.arguments&.arguments&.first&.slice=="self"
    raise unless method && !method.receiver
    name=n.name
    edges=calls.select{|_,c|Array(c["method_decls"]).include?("::ModNote.#{name}")}
    raise unless edges.one? && edges.first.first==file && edges.first.last["start"]=={"line"=>n.location.start_line,"column"=>n.location.start_column}
    deps=%w[closed_mod_note story_instance stable_constant singleton_lookup unsaved_readers]
    deps<<"reject_preserves_self" unless blocks.empty?
    raise unless blocks.empty? || blocks==[:reject!]
    args=n.arguments.arguments
    raise unless args.drop(1).all?{|a|Prism::StringNode===a}
    active=!held.intersect?(deps)
    pattern=/^  def self\.#{Regexp.escape(name)}: \(untyped story.*$/
    raise unless base.scan(pattern).size==1
    if active
      body.sub!(pattern){|line|line.sub("untyped story","(::Story & ::Story::_Unsaved) story").sub("untyped reason","::String reason")}
    end
    rows<<{name:,method:method.name,blocks:,active:,deps:,edges:}
  end
  n.compact_child_nodes.each{|c|walk.call(c,method,Prism::CallNode===n && n.block.equal?(c) ? blocks+[n.name] : blocks)}
end
walk.call(tree.value,nil,[])
raise unless rows.size==4
File.write("#{root}/sig/sigfactory/mod_note.rbs",body)
File.write("#{root}/self179-proof.json",JSON.pretty_generate({rows:,source:Digest::SHA256.hexdigest(src),base:Digest::SHA256.hexdigest(base)}))
