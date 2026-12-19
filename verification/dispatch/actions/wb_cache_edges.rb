require "json"
require "digest"
require "prism"
root,out=ARGV
file="app/models/embed_provider.rb"
path=File.join(root,file)
sha=Digest::SHA256.file(path).hexdigest
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
nodes=[]
tree=Prism.parse_file(path)
raise unless tree.success?
tree.value.breadth_first_search{|n|nodes<<n;false}
fetch_one=lambda do |kind,name,line|
  set=nodes.select{|n|n.type==kind && n.location.start_line==line && (!name || n.name==name)}
  raise kind.to_s unless set.one?
  set.first
end
pair=fetch_one.call(:array_node,nil,148)
raise unless pair.elements.map(&:name)==[:presence,:embed_providers]
guard=fetch_one.call(:unless_node,nil,150)
eq=guard.predicate
raise unless eq.name==:== && eq.receiver.safe_navigation? && eq.receiver.name==:source
raise unless eq.arguments.arguments.map(&:name)==[:source]
write=fetch_one.call(:instance_variable_write_node,:@resolution,150)
raise unless write.value.name==:resolve && write.value.arguments.arguments.first.name==:source
raise unless nodes.select{|n|n.respond_to?(:name) && n.name==:@resolution}.map(&:type).sort==
  [:instance_variable_read_node,:instance_variable_write_node]
ctor=fetch_one.call(:call_node,:new,157)
raise unless ctor.arguments.arguments.map(&:name)==[:source,:entries,:build]
unpack=fetch_one.call(:multi_write_node,nil,155)
raise unless unpack.lefts.map(&:name)==[:raw,:account_entries] && unpack.value.name==:source
# A cache hit bypasses the call. Publication is after the RHS, never before unpack.
paths={
  cold:{calls:["BasicObject#==","resolve"],requires:%w[initial_nil nil_equality]},
  hit:{calls:["Resolution#source","Array#=="],requires:%w[writer reader prior_pair array_equality]},
  replace:{calls:["Resolution#source","Array#==","resolve"],requires:%w[writer reader prior_pair array_equality]},
  unknown:{calls:["unknown comparison","possible resolve"],requires:%w[unknown_owner]}
}
hold=ENV.fetch("HOLD","").split(",")
common=%w[normal_read ordered ordinary_dispatch no_reflection stable_binding]
paths.each do |key,row|
  req=row.fetch(:requires)+common
  req+=%w[fresh_outer no_outer_alias] if key==:replace
  row[:raw]=key!=:hit && key!=:unknown && (req & hold).empty?
  row[:second]=row[:raw] && (hold & %w[db nested_effect]).empty?
  row[:requires]=req
end
File.write(out,JSON.pretty_generate({file:file,sha:sha,paths:paths,
  spans:[pair,eq,write,unpack,ctor].map{|n|[n.type,n.location.start_offset,n.location.end_offset]},
  assumes:"only nil or the ordinary frozen Struct from this writer, no external cache writes or reentry; new outer pair inaccessible to element comparisons except through reflection; stable core methods",
  verified:false,rename:false}))
