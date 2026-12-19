# frozen_string_literal: true
require_relative "write_effect"
root = ARGV.fetch(0)
source = File.read(File.join(root,"app/models/search.rb"))
client = File.read(File.join(root,"app/controllers/search_controller.rb"))
proof = WriteEffect.summary(source,:invalid) or raise
local = WriteEffect.sites(source,proof)
external = WriteEffect.sites(client,proof,external:true)
raise unless local.size == 8 && external.one?
raise unless (local+external).all? { _1[:post] == {:@invalid_because=>"::String",:@results_count=>"::Integer"} }
raise if WriteEffect.summary(source.sub("@results_count = 0","return if reason"),:invalid)
raise unless WriteEffect.sites(client.sub("@search.invalid","@search = other; @search.invalid"),proof,external:true).empty?
unknown = client.sub(/@search.invalid\(.*\)/,"@search.invalid(raw)")
raise unless WriteEffect.sites(unknown,proof,external:true).first[:post] == {:@results_count=>"::Integer"}
raise unless WriteEffect.sites(source+"\n",proof).empty?
p proof
p (local+external).map { _1.values_at(:caller,:line) }
if ENV["COUNT_BRANCHES"] == "1"
  require_relative "spine_exits"
  index = CountScopeGraph.index(root)
  exit = SpineExits.join(source,RelationSpine.trace(source,:perform_story_search!,index))
  combined = WriteEffect.with_exit(proof,exit) or raise
  raise if WriteEffect.with_exit(proof.merge(source:"stale"),exit)
  raise if WriteEffect.with_exit(proof,exit.merge(helper:[:other,*exit[:helper].drop(1)]))
  full = WriteEffect.sites(source,combined)+WriteEffect.sites(client,combined,external:true)
  raise unless full.size == 9 && full.all? { _1[:post][:@results] == "::Comment::ActiveRecord_Relation | ::Story::ActiveRecord_Relation" }
  puts full.first[:post]
end
