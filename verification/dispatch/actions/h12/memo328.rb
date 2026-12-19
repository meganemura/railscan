require "prism"
require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
path="app/helpers/application_helper.rb"
tree=Prism.parse(src.fetch(path)).value
d=tree.breadth_first_search{|n|Prism::DefNode===n && n.name==:filtered_tags}
write=d.body.body.first
raise unless d.body.body.one? && Prism::InstanceVariableOrWriteNode===write
branch=write.value
raise unless branch.predicate.slice=="@user"
entries=[branch.statements,branch.subsequent.statements].map do |b|
  raise unless b.body.one?
  call=b.body.first
  case [call.receiver.slice,call.name]
  when ["@user",:tag_filter_tags]
    {line:call.location.start_line,type:"::Tag::ActiveRecord_Associations_CollectionProxy",deps:%w[user_domain tag_filter_tags through_proxy]}
  when ["Tag",:where]
    {line:call.location.start_line,type:"::Tag::ActiveRecord_Relation",deps:%w[tag_constant where_hash]}
  else raise
  end
end
sites=[]
src.each do |p,s|
  next unless s.include?(write.name.to_s)
  Prism.parse(s).value.breadth_first_search do |n|
    sites<<[p,n.location.start_line] if n.type.to_s.match?(/instance_variable_.*(write|target)_node/) && n.name==write.name
    false
  end
end
raise unless sites==[[path,write.location.start_line]]
held=ENV.fetch("HOLD","").split(",")
entries.each{|e|e[:supported]=!held.intersect?(e[:deps])}
deps=%w[ordinary_control stable_dispatch no_external_writes initially_nil_or_valid]
active=entries.all?{|e|e[:supported]} && !held.intersect?(deps)
type=active ? "("+entries.map{|e|e[:type]}.join(" | ")+")" : "untyped"
sig=File.read("tmp/pre328.rbs")
sig.sub!(/^(  def filtered_tags: .*\} -> )::Tag::ActiveRecord_Relation$/){$1+type} or raise
File.write("#{root}/sig/sigfactory/application_helper.rbs",sig)
File.write("#{root}/memo328.json",JSON.pretty_generate({pins:,sites:,entries:,deps:,active:,type:}))
