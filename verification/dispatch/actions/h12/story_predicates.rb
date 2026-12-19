require "json"
require "digest"
require "rbs"
root,out=ARGV
pin=Digest::SHA256.file("#{root}/app/models/story.rb").hexdigest
raise unless pin=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
file="sig/sigfactory/story.rbs"
sig=File.read("#{out}/#{file}")
user=File.read("#{out}/sig/sigfactory/user.rbs")
hold=ENV["HOLD"]
rows={"can_have_images?"=>["bool",%w[standard_user moderator_predicate hat_any]],
      "is_resubmit?"=>["bool",%w[similar_relation relation_any standard_not]],
      "can_be_seen_by_user?"=>["bool?",%w[standard_user moderator_predicate user_or_nil standard_equality]]}.map do |name,(type,requires)|
  deps=requires+%w[stable_lookup ordinary_exits]
  active=!deps.include?(hold)
  active &&=user.include?("def is_moderator?: () -> bool") if deps.include?("moderator_predicate")
  active &&=sig.include?("def similar_stories: () ?{ (?) -> untyped } -> ::Story::ActiveRecord_Relation") if deps.include?("similar_relation")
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
File.write("#{out}/predicate-proof.json",JSON.pretty_generate({pin:,rows:,hold:,verified:false}))
