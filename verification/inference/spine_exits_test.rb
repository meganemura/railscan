require_relative "spine_exits"
root = ARGV.fetch(0)
index = CountScopeGraph.index(root)
source = File.read(File.join(root,"app/models/search.rb"))
run = lambda do |s,i=index|
  SpineExits.join(s,RelationSpine.trace(s,:perform_story_search!,i))
end
result = run.call(source) or raise
raise unless result[:normal] == %w[::Comment::ActiveRecord_Relation ::Story::ActiveRecord_Relation ::Array[::Topic]]
raise unless result[:exits].size == 4 && result[:spine][:effects].size == 11
raise if run.call(source.sub("for_presentation(@searcher)","for_presentation"))
raise if run.call(source.sub("query = Topic.base", "query = nil; query = Topic.base"))
raise if run.call(source.sub('return invalid("Doesn', 'return other("Doesn'))
raise if run.call(source.sub("searched_model.none","searched_model.first"))
raise if run.call(source,index.reject { |k,_| k == %w[Topic for_presentation] })
p result.slice(:normal,:exits,:selector,:helper)
require_relative "spine_cache"
require_relative "relation_rebinding"
cache = lambda do |s|
  proof = run.call(s) or next
  edge = RelationRebinding.derive(s,:perform_comment_search!,index,proof) or next
  extra = {perform_comment_search!:edge}
  raise if SpineCache.derive(s,proof,:results)
  SpineCache.derive(s,proof,:results,extra)
end
joined = cache.call(source) or raise
raise unless joined[:values] == result[:normal].sort && joined[:writes].size == 4
raise if cache.call(source.sub("@results = nil","@results = 1"))
raise if cache.call(source.sub("@results = nil","@results ||= nil"))
raise if cache.call(source.sub("@results = nil","instance_variable_set(:@results, 0)"))
p joined.slice(:writes,:values)
raise if cache.call(source.sub("query = query.search","query = Story.search"))
raise if cache.call(source.sub("query = query.search","query = query.unknown"))
raise unless joined[:extra].values.first[:exits].size == 4
require_relative "memo_yields"
client = File.read(File.join(root,"app/controllers/search_controller.rb"))
entry = {boot: :hypothetical,source:joined[:proof][:spine][:source],client:Digest::SHA256.hexdigest(client),
  closed:true,stable:true,standard:true,holder: :@search,none_targets:joined[:proof][:helper].last}
block = MemoYields.derive(joined,source,client,entry) or raise
p block.slice(:sites,:empty)
raise unless block[:sites].map { _1.drop(1) } == [[:map,"::Topic"],[:each,"::Topic"]]
raise if MemoYields.derive(joined,source,client,entry.merge(stable:false))
raise if MemoYields.derive(joined,source,client,entry.merge(none_targets:[]))
changed = client.sub("what == :stories","what == :comments")
raise if MemoYields.derive(joined,source,changed,entry.merge(client:Digest::SHA256.hexdigest(changed)))
raise unless block[:allocation][:caller] == :index
["@search = Search.new({}, nil)", "@search.send(:initialize, {}, nil)", "@search ||= other"].each do |op|
  changed = client.sub("votes = Vote", "#{op}; votes = Vote")
  raise if MemoYields.derive(joined,source,changed,entry.merge(client:Digest::SHA256.hexdigest(changed)))
end
changed = source.sub("def results\n", "def reset; @what = :stories; end\n  def results\n")
new_cache = cache.call(changed) or raise
raise if MemoYields.derive(new_cache,changed,client,entry.merge(source:Digest::SHA256.hexdigest(changed)))
