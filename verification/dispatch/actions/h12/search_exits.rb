require "rbs"
require "json"
require "digest"
out=ARGV.fetch(0)
path="app/models/search.rb"
pin=Digest::SHA256.file("#{out}/#{path}").hexdigest
raise unless pin=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
file="#{out}/sig/sigfactory/search.rbs"
sig=File.read(file)
topic=File.read("#{out}/sig/sigfactory/topic.rbs")
raise unless %w[self.base for_presentation].all?{|m|topic.lines.any?{|l|l.include?("def #{m}:") && l.end_with?("-> ::Topic::ActiveRecord_Relation\n")}}
types="(::Comment::ActiveRecord_Relation | ::Story::ActiveRecord_Relation | ::Array[::Topic])"
deps=%w[topic_base relation_chain standard_to_a invalid_none standard_none normal_dispatch]
hold=ENV.fetch("HOLD","").split(",")
rows={"perform_story_search!"=>[types,deps],"perform!"=>[types,deps+%w[comment_relation]],"results"=>[types,deps+%w[comment_relation closed_cache stable_what no_array_mutation stable_self stable_map stable_each no_reentry]],
      "page_count"=>["::Integer",%w[integer_to_i integer_division]],
      "results_count"=>["::Integer",%w[closed_new no_group_topic standard_count stable_writes]]}.map do |name,(type,needs)|
  old="def #{name}: () ?{ (?) -> untyped } -> untyped"
  raise name unless sig.scan(old).one?
  active=(hold & (needs+[name])).empty?
  sig=sig.sub(old,old.delete_suffix("untyped")+type) if active
  {name:,needs:,type:,active:}
end
require_relative "search_values"
sig,extra=SearchValues.apply(sig,File.read("#{out}/#{path}"),hold)
rows.concat(extra)
RBS::Parser.parse_signature(sig)
File.write(file+".new",sig)
File.rename(file+".new",file)
File.write("#{out}/search-exits.json",JSON.pretty_generate({pin:,rows:,hold:,verified:false}))
