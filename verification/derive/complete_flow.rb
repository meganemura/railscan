# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "f4d9da6652bda247eea823c3965aca1f15d281a29797dfc58cadbdc899535623"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "03cf79814cc1fb76408db5355c0bbfdd1803b270de8890fdee88c725b5bf3d25"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
lb = cut.shift
sponge = "#{lb}/extras/sponge.rb"
external = {"extras/pushover.rb"=>"427c3a35ca38b2e2d87032a1f7c1d7204098dfdd06f7fbfeebadc5a3bc508c0b",
  "config/initializers/telebugs.rb"=>"f9f23ca353c0223d8305ca95547bd20f938781b90fd4e38b6e077e87c096d783",
  "db/schema.rb"=>"4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"}
external.each { |path,sha| raise unless Bridge133.sha("#{lb}/#{path}") == sha }
raise unless Bridge133.sha(sponge) == "54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
laws = {
  "tags"=>"TopicsController#multi_tag Tag.where, no replacement before RSS helper",
  "sponge"=>"Sponge.fetch success or nil through redirects, perform returns to decode only after nil guard",
  "form"=>"UsersController#ban standard scalar text field reason, not implied by blank? guard alone",
  "stories"=>"StoriesController merged array of Story or Topic.stories_headline_first relation",
  "notes"=>"ModNote internal keyword hash, associated User and moderator, String interpolation, optional Time.current",
  "terms"=>"SearchParser nonempty term/shortword Parslet::Slice, strip_operators String",
  "notify"=>"development or disabled => nil, pushover => Sponge success/nil or rescue Telebugs.capture",
  "logger"=>"Telebugs.log normal Logger#info true, rescue Rails.logger.error true/nil with standard broadcasts",
  "predicate"=>"sufficient input only, no inferred callers. Non-null integer IDs, equality or IN on Vote.where",
  "dispatch"=>"pinned callers, closed input domain, prior undischarged return contracts and stable dispatch"
}
raise unless (cut-laws.keys).empty?
plans = []
add = lambda do |i,added,dep,paths,private_method=false|
  r = defs.fetch(i)
  owner,side,name = r[:key]
  before = r[:slots].map { a[_1[:index]].last }
  after = before.zip(added).map { |x,y| x || y }
  raise unless r[:signature].all? { _1.first == "req" }
  deps = [*dep,"dispatch"]
  sites = paths.to_h { |p| [p,Bridge133.sha("#{root}/app/#{p}")] }
  plans << {slot:i,before:before,added:added,after:after,source:r[:body],sites:sites,deps:deps}
  next unless (cut & deps).empty?
  fragment << "class #{owner}\n  #{private_method ? 'private ' : ''}def #{side=="singleton" ? "self." : ""}#{name}: (#{after[0...-1].join(", ")}) -> (#{after.last})\nend\n"
  r[:slots].zip(after).each { |s,t| a[s[:index]][1] = t }
end
add.call(274,["::ActiveRecord::Relation",nil],"tags",%w[controllers/topics_controller.rb],true)
add.call(392,["::Net::HTTPSuccess",nil],"sponge",%w[jobs/fetch_iana_tlds_job.rb],true)
add.call(461,[nil,nil,"::String",nil],"form",%w[controllers/users_controller.rb models/user.rb])
add.call(545,["::Array[::Story] | ::ActiveRecord::Relation",nil],"stories",%w[controllers/stories_controller.rb models/topic.rb])
add.call(773,["{ moderator: ::User, user: ::User, note: ::String, ?created_at: ::Time | ::ActiveSupport::TimeWithZone }",nil],"notes",%w[models/mod_note.rb])
add.call(840,["::String | ::Parslet::Slice",nil],"terms",%w[models/search_parser.rb models/search.rb views/search/index.html.erb])
push,ok = Open3.capture2e("lean","#{__dir__}/PushExit.lean")
raise push unless ok.success?
output = JSON.parse(push.lines.last).join(" | ")
add.call(417,[nil,output],%w[notify sponge logger],%w[jobs/notify_message_job.rb models/user.rb])
add.call(422,[nil,nil,output],%w[notify sponge logger],%w[jobs/notify_mod_mail_message_job.rb models/user.rb])
# Optional, separate experimental domain. Never claim these are the caller types.
votes = File.read("#{lb}/db/schema.rb").split('create_table "votes"').last.split(/^  end/).first
keys = defs.fetch(1128)[:node].body.body[1].receiver.arguments.arguments.first.elements
args = keys.first(2).map do |assoc|
  name = assoc.key.unescaped
  raise unless votes.include?('t.bigint "' + name + '", null: false')
  raise unless %w[user_id story_id].include?(name)
  "::Integer | ::Array[::Integer]"
end
raise unless args.size == 2
add.call(1128,args+[nil],"predicate",%w[models/vote.rb])
Dir.mkdir(out)
proof = "#{out}/completion.json"
File.write(proof,JSON.generate(plans.map { _1.slice(:before,:added,:after) }))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/Complete.lean",proof)
raise log unless ok.success?
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/origins.json",JSON.pretty_generate({plans:plans,push:push,external:external,laws:laws,digest:digest,sponge:Bridge133.sha(sponge),cut:cut,stats:stats,log:log}))
p stats
