require "rbs"
require "digest"
require "json"
root,out=ARGV
file="sig/sigfactory/comment.rbs"
pin=Digest::SHA256.file("#{root}/app/models/comment.rb").hexdigest
raise unless pin=="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
sig=File.read("#{out}/#{file}")
relation="::Comment::ActiveRecord_Relation"
raise unless sig.include?("def self.none: () -> #{relation}") && sig.include?("def from_thread_rcte: (*untyped, **untyped) -> #{relation}")
hold=ENV["HOLD"]
rows={"parents"=>%w[none with_recursive select_fields from order],
      "recent_threads"=>%w[none with_recursive from_thread_rcte],
      "story_threads"=>%w[none with_recursive from_thread_rcte select_fields]}.map do |name,edges|
  deps=edges+%w[stable_lookup standard_relation normal_exits]+[name]
  active=!deps.include?(hold)
  originals=File.readlines("#{root}/#{file}").select{|s|s.match?(/def (?:self\.)?#{name}:/)}
  raise name unless originals.size==(name=="parents" ? 1 : 3)
  originals.each do |old|
    raise unless old.end_with?(" -> untyped\n")
    new_line=old.delete_suffix("untyped\n")+relation+"\n"
    sig=sig.gsub(new_line,old)
    forwarded=old.include?("forwards_to")
    sig=sig.gsub(old,new_line) if active && !(forwarded && hold=="delegation")
  end
  {name:,deps:,active:,forwarded:active && name!="parents" && hold!="delegation"}
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/threads.json",JSON.pretty_generate({pin:,hold:,rows:,verified:false}))
