require "digest"
require "json"
require "rbs"
root,out=ARGV
path="app/models/story.rb"
pin=Digest::SHA256.file("#{root}/#{path}").hexdigest
raise unless pin=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
file="sig/sigfactory/story.rbs"
sig=File.read("#{out}/#{file}")
raise unless sig.include?("def self.find_similar_by_url: (untyped url) ?{ (?) -> untyped } -> ::Story::ActiveRecord_Relation")
hold=ENV["HOLD"]
common=%w[none find_similar_by_url where_not outside_topic_of preload load stable_lookup]
rows={"similar_stories"=>["::Story::ActiveRecord_Relation",[]],
      "public_similar_stories"=>["::Array[::Story]",%w[block_select standard_records]],
      "most_recent_similar"=>["::Story?",%w[first]]}.map do |name,(type,extras)|
  deps=common+extras
  active=!deps.include?(hold)
  line=File.readlines("#{root}/#{file}").find{|s|s.include?("def #{name}:")}
  raise unless line.end_with?(" -> untyped\n")
  typed=line.delete_suffix("untyped\n")+type+"\n"
  raise unless [line,typed].one?{|v|sig.scan(v).one?}
  sig=sig.sub(typed,line)
  sig=sig.sub(line,typed) if active
  {name:,deps:,active:,type:}
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/similar-proof.json",JSON.pretty_generate({pin:,rows:,hold:,verified:false}))
