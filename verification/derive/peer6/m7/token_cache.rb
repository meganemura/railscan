require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"controllers/concerns/authentication/token_lookup.rb"=>"49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250",
      "controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
      "models/oauth/access_token.rb"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef",
      "models/api_token.rb"=>"b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8"}
pins.each{|f,h|pin("#{app}/app/#{f}",h)}
Dir.glob("#{app}/{app,lib}/**/*.rb").each do |f|
  next if pins.keys.take(2).include?(f.delete_prefix("#{app}/app/"))
  raise f if File.binread(f).match?(/@(?:api_token_by_header|access_token_by_header|authenticated_by)\b|\bset_authenticated_by\b/)
end
a=JSON.parse(pin("#{prior}/decoded.json","6f4360bd9638ca7d7fceb051c2daca80e1a70ee028461545f36dcd07222c259c"))
e,d=JSON.parse(pin("#{prior}/certificate.json","1f11bbd5b86f2c68bffa40aa95c4a2251337f5587a99d483efda400a8510a9f3"))
raise unless e==d
facts={87=>"::ApiToken?",464=>"::Oauth::AccessToken | nil",148=>"::String?",134=>"::ActiveSupport::StringInquirer"}
facts.each{|i,t|raise unless a.fetch(i-2)["type"]==t}
log,ok=Open3.capture2e("lean",File.join(__dir__,"TokenCache.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
premises={1001=>"fresh controller and complete ivar writers; defined? distinguishes cached nil",
  1002=>"standard scope forwarding and relation lookup; oauth_request_value includes String?",
  1003=>"same dispatch and receiver; no cache clearing, reflective calls or mode mutation",
  1004=>"manual source mapping; standard StringInquirer tests; all normal branches covered"}
rules={149=>["("+facts[464]+")",464,148,1001,1002],150=>[facts[87],87,148,1001,1002],
  151=>["(::Oauth::AccessToken | ::ApiToken | nil)",149,150,1004],
  131=>[facts[134]+"?",149,150,134,1004],132=>[facts[134]+"?",131,151,1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,premises:premises,rules:rules,
  receiver_only:[149,1001,1003,1004],withdrawal:"drop overlay; never narrow global lookup from mode"}))
apply_overlay(prior,out,a,e,d,rules)
