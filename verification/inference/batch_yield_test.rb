# frozen_string_literal: true
require_relative "batch_yield"
require_relative "view_elements"
root = ARGV.fetch(0)
s,c,m,v,schema = %w[app/models/search.rb app/controllers/search_controller.rb app/models/topic.rb app/models/vote.rb db/schema.rb].map { File.read(File.join(root,_1)) }
index = CountScopeGraph.index(root)
exit = SpineExits.join(s,RelationSpine.trace(s,:perform_story_search!,index))
other = RelationRebinding.derive(s,:perform_comment_search!,index,exit)
cache = SpineCache.derive(s,exit,:results,{perform_comment_search!:other})
entry = {boot: :hypothetical,source:Digest::SHA256.hexdigest(s),client:Digest::SHA256.hexdigest(c),
  closed:true,stable:true,standard:true,holder: :@search,none_targets:exit[:helper].last}
yields = MemoYields.derive(cache,s,c,entry) or raise
run = ->(model=m,source=v,client=c) { BatchYield.join(client,yields,model,source,schema,"votes") }
result = run.call.fetch(0)
raise unless result[:element] == "::Topic" && result[:writes].all? { _1[:same] }
raise unless result[:writes].map { _1[:operand] } == ["::Integer?","::String?"]
raise unless run.call(m.sub("class Topic","class Story")).empty?
raise unless run.call(m.sub(":current_vote, :integer",":current_vote, :string")).first[:writes].count { _1[:same] } == 1
raise if run.call(m,v,c+"\n")
raise if MemoYields.derive(cache,s,c,entry.merge(stable:false))
raise unless run.call(m,v.sub("def self.story_votes_by_user","def self.other")).empty?
puts JSON.generate(result)
require_relative "batch_predicates"
predicates = BatchPredicates.after_writes(m,result)
raise unless predicates.map { _1[:method] } == [:current_flagged?,:current_upvoted?]
predicates.each { RBS::Parser.parse_signature("class Topic\n  #{_1[:rbs]}\nend") }
raise if BatchPredicates.after_writes(m+"\n",result)
override = m.sub("def current_flagged?","def current_vote; external; end\n  def current_flagged?")
raise unless BatchPredicates.after_writes(override,run.call(override).first).empty?
puts JSON.generate(predicates)
