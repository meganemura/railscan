require_relative "forward_catalog"
app,root,form,out=ARGV
File.readlines("#{__dir__}/template_reader_path.sha256").each do |line|
  sha,path=line.split
  pin("#{app}/#{path}",sha)
end
calls,(ids,flags)=JSON.parse(pin(form,"490e78c4293f778fdecb44935bca28b582587f2a97ff16a75a39cb3416419c18"))
ids.each{|i|calls[i]["actual"][0]["tags"]=%w[::Page ::Section ::Picture nil];flags[i]=true}
b,n=builder(root)
edges=[]
def targets(t)
  case t
  when RBS::Types::Bases::Bool then ["bool"]
  when RBS::Types::Optional then targets(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|u|targets(u)}
  when RBS::Types::ClassInstance then [t.name.to_s]
  else raise t.to_s
  end
end
{"Book"=>[:leaves],"Book::ActiveRecord_Relation"=>[:with_attached_cover,:ordered],
 "Leaf::ActiveRecord_Associations_CollectionProxy"=>[:active],
 "Leaf::ActiveRecord_Relation"=>[:with_leafables,:positioned],
 "Leaf"=>[:page,:page?,:leafable],"Edit"=>[:page],"Page"=>[:body,:html_preview],
 "ActionText::Markdown"=>[:to_html,:content],"self.Book"=>[:accessable_or_published]}.each do |key,methods|
  k="::"+key.delete_prefix("self.")
  defn=key.start_with?("self.") ? b.build_singleton(n.fetch(k)) : b.build_instance(n.fetch(k))
  methods.each do |name|
    m=defn.methods[name]
    raise "#{key} #{name}" unless m && m.accessibility==:public && m.method_types.one?
    t=m.method_types.first
    raise unless t.type.required_positionals.empty? && t.type.required_keywords.empty? && t.type.trailing_positionals.empty? && !t.block&.required
    edges<<{src:key.start_with?("self.") ? "Book.class" : k,op:name.to_s,dst:targets(t.type.return_type),owner:m.defined_in.to_s,sig:t.to_s}
  end
end
guard=edges.find{|e|e[:op]=="page?"}
assoc=edges.find{|e|e[:op]=="leafable"}
raise unless guard[:dst]==["bool"] && assoc[:dst].sort==%w[::Page ::Section ::Picture nil].sort
edges<<{src:"::Leaf",op:"page?+leafable",dst:["::Page","nil"],owner:"delegated_type",sig:[guard,assoc]}
%w[Book Leaf].each{|k|edges<<{src:"::#{k}::ActiveRecord_Relation",op:"yield",dst:["::#{k}"],owner:"api",sig:"each"}}
books=%w[Book.class accessable_or_published with_attached_cover ordered yield]
leaves=%w[::Book leaves active with_leafables positioned]
entries=[leaves+["yield"],["::Leaf"]]
html=%w[page body to_html]
paths={9=>[books],19=>[leaves],30=>[["::Leaf",*html]],38=>entries,
       40=>entries.map{|a|a+%w[page?+leafable body content]},39=>entries.map{|a|a+%w[page html_preview]},57=>[["::Leaf",*html]],58=>[["::Edit",*html]]}
checks=paths.map do |i,ps|
  raise if flags[i] || calls[i]["actual"]!=[{"key"=>"0","tags"=>[]}]
  {idx:i,paths:ps.map{|src,*ops|{src:,ops:}}}
end
File.write(out,JSON.generate({calls:,flags:,edges:,checks:}))
