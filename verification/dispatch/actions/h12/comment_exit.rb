require "json"
require "digest"
require "rbs"
root,inventory,archive,out=ARGV
d=JSON.parse(File.read(inventory))
path="#{root}/app/models/comment.rb"
pin="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
raise unless d["hashes"][path]==pin && Digest::SHA256.file(path).hexdigest==pin
schema=Digest::SHA256.file("#{archive}/db/schema.rb").hexdigest
raise unless schema=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
sites=d["sites"].select{|s|s["path"]==path}
raise unless sites.map{|s|s["expr"]}==["send(k)","send(k.values.first)"]
direct=sites.first.fetch("symbols")
raise unless direct==%w[short_id created_at last_edited_at is_deleted is_moderated score flags depth]
extra=%w[markeddown_comment comment]
sites.each_with_index{|s,i|s["candidates"]=i.zero? ? direct : extra}
file="sig/sigfactory/comment.rbs"
sig=File.read("#{out}/#{file}")
routes=File.read("#{out}/sig/sigfactory/routes.rbs")
helpers=File.read("#{root}/sig/sigfactory/_route_helpers.rbs")
edges=(direct+%w[comment gone_text]).map do |name|
  line=sig.lines.find{|l|l.include?("def #{name}:")}
  raise name unless line && line.match?(/ -> (::String|::Integer|::ActiveSupport::TimeWithZone|bool)\??$/)
  line.strip
end
deps=%w[stable_lookup no_keys_mutation normal_send closed_self schema_readers no_symbol_fields standard_html_safe standard_route_set no_hidden_exits]
hold=ENV["HOLD"]
active=!deps.include?(hold) && routes.match?(/def self.comment_target_url: .* -> ::String$/) && helpers.match?(/def comment_short_id_url: .* -> ::String$/)
old="def as_json: (?untyped _options) ?{ (?) -> untyped } -> untyped"
record="{ short_id: ::String?, created_at: ::ActiveSupport::TimeWithZone?, last_edited_at: ::ActiveSupport::TimeWithZone?, is_deleted: bool?, is_moderated: bool?, score: ::Integer?, flags: ::Integer?, parent_comment: ::String?, comment: ::String?, comment_plain: ::String?, depth: ::Integer?, commenting_user: ::String?, short_id_url: ::String, url: ::String }"
projection=ENV["RECORD"] ? record : "::Hash[::Symbol, (::String | ::Integer | ::ActiveSupport::TimeWithZone | bool | nil)]"
new_line=old.delete_suffix("untyped")+projection
prefix=old.delete_suffix("untyped")
lines=sig.lines.select{|l|l.strip.start_with?(prefix)}
raise unless lines.one?
raise unless [old,prefix+record,prefix+"::Hash[::Symbol, (::String | ::Integer | ::ActiveSupport::TimeWithZone | bool | nil)]"].include?(lines.first.strip)
sig=sig.sub(lines.first.strip,old)
sig=sig.sub(old,new_line) if active
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/comment-proof.json",JSON.pretty_generate({record:,projection:,sites:,pin:,schema:,deps:,edges:,hold:,active:,verified:false}))
p active
