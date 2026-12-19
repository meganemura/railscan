# frozen_string_literal: true
require_relative "write_continuation"
root = ARGV.fetch(0)
source = File.read(File.join(root,"app/models/search.rb"))
client = File.read(File.join(root,"app/controllers/search_controller.rb"))
index = CountScopeGraph.index(root)
run = lambda do |s,c|
  exit = SpineExits.join(s,RelationSpine.trace(s,:perform_story_search!,index))
  proof = WriteEffect.with_exit(WriteEffect.summary(s,:invalid),exit)
  WriteContinuation.derive(s,c,proof)
end
result = run.call(source,client)
raise unless result.one? && result.first[:skipped] == "perform!" && result.first[:bypass] == :open
p result.first
["other.results","@search.perform!","@search&.results","@search.results(1)"].each do |read|
  raise if run.call(source,client.sub("@results = @search.results","@results = #{read}")).any?
end
raise if run.call(source,client.sub("@results = @search.results","reset; @results = @search.results")).any?
raise if run.call(source.sub("@results ||= perform!","@results = perform!"),client).any?
require_relative "spine_cache"
require_relative "relation_rebinding"
exit = SpineExits.join(source,RelationSpine.trace(source,:perform_story_search!,index))
proof = WriteEffect.with_exit(WriteEffect.summary(source,:invalid),exit)
other = RelationRebinding.derive(source,:perform_comment_search!,index,exit)
cache = SpineCache.derive(source,exit,:results,{perform_comment_search!:other})
project = ->(c) { WriteContinuation.storage(source,c,proof,cache) }
field = project.call(client) or raise
raise unless field[:facts].size == 3 && field[:types] == (cache[:values]+["nil","[]","::CommentVoteHydrator"]).sort
raise if project.call(client.sub("@results = []","@results = [1]"))
raise if project.call(client.sub("@results = []","@results ||= []"))
raise if project.call(client.sub("@results = []","@results = []; @results = other"))
raise if project.call(client.sub("@results = []","@results = []; @results << 1"))
raise if project.call(client.sub("CommentVoteHydrator.new","CommentVoteHydrator.build"))
raise if WriteContinuation.storage(source,client,proof,nil)
require "rbs"
signature = "class SearchController\n  #{field[:field]}: (#{field[:types].join(" | ")})\nend"
RBS::Parser.parse_signature(signature)
puts signature
require_relative "write_template"
template = File.read(File.join(root,"app/views/search/index.html.erb"))
status = WriteTemplate.obligations(template,field[:field])
p status
raise unless status[:sites] == [[144,:escape],[148,:iteration]] && !status[:verified]
raise unless WriteTemplate.obligations("<% @results = [] %>",:@results)[:sites] == [[1,:write]]
raise unless WriteTemplate.obligations("<% @results << 1 %>",:@results)[:sites] == [[1,:escape]]
