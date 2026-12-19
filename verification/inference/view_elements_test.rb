# frozen_string_literal: true
require_relative "view_elements"
root = ARGV.fetch(0)
s,c,v,w = %w[models/search.rb controllers/search_controller.rb views/search/index.html.erb models/comment_vote_hydrator.rb].map { File.read(File.join(root,"app",_1)) }
index = CountScopeGraph.index(root)
exit = SpineExits.join(s,RelationSpine.trace(s,:perform_story_search!,index))
other = RelationRebinding.derive(s,:perform_comment_search!,index,exit)
cache = SpineCache.derive(s,exit,:results,{perform_comment_search!:other})
run = lambda do |client,view,wrapper|
  entry = {boot: :hypothetical,source:Digest::SHA256.hexdigest(s),client:Digest::SHA256.hexdigest(client),
    closed:true,stable:true,standard:true,holder: :@search,none_targets:exit[:helper].last}
  ViewElements.derive(s,client,view,wrapper,cache,entry,action: :ignore_searx,template: :index)
end
proof = run.call(c,v,w) or raise
p proof[:sites]
raise unless proof[:sites] == [[144,"topics/topic","topic","::Topic"],[148,:each,:res,"::Comment"]]
raise if run.call(c.sub("Hydrator.new(@search.results","Hydrator.new(other"),v,w)
raise if run.call(c,v.sub("collection: @results","collection: other"),w)
raise if run.call(c,v,w.sub("yield hydrate(c)","yield nil"))
require_relative "view_receivers"
bindings = ViewReceivers.bindings(v,proof) or raise
raise unless bindings.last == [149,"comments/comment","comment","::Comment"]
bindings.each do |binding|
  dir,name = binding[1].split("/")
  partial = File.read(File.join(root,"app/views",dir,"_#{name}.html.erb"))
  result = ViewReceivers.project(binding,partial) or raise
  raise unless result[:sites].size == (binding[2] == "topic" ? 19 : 61) && result[:sites].uniq.size == result[:sites].size
  p [binding,result[:sites].size,result[:sites].uniq.size,result[:sites].take(5)]
  raise if ViewReceivers.project(binding,partial+"<% #{binding[2]} = nil %>")
  raise if ViewReceivers.project(binding,partial.sub("locals:","not_locals:"))
end
