require "digest"
require "json"
require "rbs"
root,out=ARGV
inventory=JSON.parse(File.read("#{out}/sites.json"))
path="#{root}/app/models/story.rb"
pin=Digest::SHA256.file(path).hexdigest
raise unless inventory["hashes"][path]==pin && pin=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
controller="app/controllers/stories_controller.rb"
raise unless Digest::SHA256.file("#{root}/#{controller}").hexdigest=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
sites=inventory["sites"].select{|s|s["path"]==path}
raise unless sites.map{|s|s["expr"]}==["send(k)","send(k.values.first)"]
calls=JSON.parse(File.read("#{out}/similar.json"))["files"].find{|f|f["path"]==controller}.fetch("calls")
proof=[[290,"first!","::Story"],[656,"first!","::Story"],[562,"new","(::Story & ::Story::_Unsaved)"],[345,"includes","::Comment::ActiveRecord_Relation"]].map do |line,name,type|
  found=calls.select{|r|r.dig("start","line")==line && r["method_name"]==name}
  raise unless found.one? && found.first.values_at("kind","return_type")==["typed",type]
  found.first
end
hold=ENV["HOLD"]
file="sig/sigfactory/story.rbs"
sig=File.read("#{out}/#{file}")
deps=%w[standard_send stable_dispatch ordinary_columns no_symbol_username closed_tags html_safe route_set no_key_mutation]
active=!deps.include?(hold) && File.read("#{out}/sig/sigfactory/routes.rbs").match?(/def self.title_url: .* -> ::String$/)
type="::Hash[::Symbol, (::String | ::Integer | ::ActiveSupport::TimeWithZone | bool | nil | ::Array[::String?])]"
old="def as_json: (?untyped options) ?{ (?) -> untyped } -> untyped"
typed="def as_json: () ?{ (?) -> untyped } -> #{type}\n             | (untyped options) ?{ (?) -> untyped } -> untyped"
raise unless [old,typed].one?{|s|sig.scan(s).one?}
sig=sig.sub(typed,old)
sig=sig.sub(old,typed) if active
RBS::Parser.parse_signature(sig)
active_comments=File.read("#{out}/sig/sigfactory/comment.rbs").include?("def self.story_threads: (untyped stories) ?{ (?) -> untyped } -> ::Comment::ActiveRecord_Relation")
entries={346=>%w[show callback_or_finder no_intervening_write standard_relation],
         578=>%w[new_record no_intervening_write block_select symbol_to_proc],
         579=>%w[new_record no_intervening_write]}.map do |line,requires|
  valid=active && !requires.include?(hold)
  valid &&=active_comments if line==346
  valid &&=sig.include?("def public_similar_stories: (untyped user) ?{ (?) -> untyped } -> ::Array[::Story]") if line==578
  {line:,requires:,valid:,extra_value:line==346 ? "::Comment::ActiveRecord_Relation" : nil,
   direct:sites.first["symbols"],indirect:%w[comments_count markeddown_description description]}
end
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/story-proof.json",JSON.pretty_generate({pin:,sites:,deps:,entries:,proof:,active:,hold:,external:"unknown Symbol",verified:false}))
