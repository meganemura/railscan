require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
      "app/models/current.rb"=>"738f5d86e44477aa7930fd5abe04e3681b5d286f7f69c4075420e2e139c28593",
      "app/models/session.rb"=>"030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2",
      "Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c"}
pins.each{|f,h|pin("#{app}/#{f}",h)}
rows=JSON.parse(pin("#{prior}/decoded.json","eb2b22204e6fab0253be4c6597cb7cde8f2403a9d7bc748123a50a052ff50e94"))
e,d=JSON.parse(pin("#{prior}/certificate.json","fd25f7275caf1adad6b61f7bbaea748a3bf01177b1f613383fcc7dd8862cdc11"))
raise unless e==d
facts={112=>"::Session",121=>"::Integer | true",124=>"true",130=>"::Session",
       132=>"::ActiveSupport::StringInquirer?",136=>"::Session",147=>"::Session | nil"}
facts.each{|i,t|raise unless rows.fetch(i-2)["type"]==t}
log,ok=Open3.capture2e("lean",File.join(__dir__,"AuthExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
premises={1001=>"normal signed permanent cookie assignment leaves string value, httponly true, same_site lax; other keys allowed, no later incompatible mutation",
  1002=>"stock cookie jar delete: absent or String, only signed writes, fresh request or encoded cookies",
  1003=>"session key initially missing or String, only request.url writes, root_url String",
  1004=>"fixed dispatch, token and session branches complete; manual source mapping",
  1005=>"Current.session= called only via authenticated_as, super stores value, session.user User or nil"}
record="{ value: ::String, httponly: true, same_site: :lax }"
base="#{record} | ::ActiveSupport::StringInquirer"
rules={135=>[record,136,1001],111=>[record,112,135,1004],129=>[record,130,111],
  127=>["(#{base} | nil)",129,132,147,1004],
  126=>["(#{base} | ::Integer | true)",127,121],
  128=>["(#{base} | true | nil)",127,124],
  120=>["::String?",1002],140=>["::String?",120],115=>["::String",1003],
  261=>["::Session",112,1005],260=>["::User?",261,1005]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,premises:premises,facts:facts,rules:rules,
  withdrawal:"drop overlay on changed facts or API; 127/126/128 inherit token arm diagnostic control"}))
apply_overlay(prior,out,rows,e,d,rules)
