require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"app/controllers/oauth/clients_controller"=>"75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd",
      "app/models/oauth/client"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
      "app/models/account"=>"b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc",
      "app/controllers/oauth/authorizations_controller"=>"9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
      "app/jobs/oauth/prune_clients_job"=>"2d2c9fb7069d9f68116d4719cca9f7f30d52bc7db285d34a1314f8e292229d8c",
      "test/models/oauth/client_test"=>"357aae70d7875d4ecdf7c0c87d4e134861bafc084da6159beaa09d1a206836ad"}
pins.each{|f,h|pin("#{app}/#{f}.rb",h)}
pin("#{prior}/sig/oauth_request_value.rbs","bb8c32dacaeca9395474d281ba604386c5060ef13c4bc76a56c50ce0e334d6e9")
a=JSON.parse(pin("#{prior}/decoded.json","ada9d2655f47d0d28cff1448d31d2b36ae0fb4ee2805922ce394bc7b22f05dae"))
e,d=JSON.parse(pin("#{prior}/certificate.json","0e7ff24650740bab47ce0a59cbc14dac457db527ebb830ca742284c5727dd451"))
raise unless e==d && a[556]["type"]=="::Integer"
raise unless [4,5,556,559,562,563,564,565,599,695].all?{|i|a[i-2]["type"]=="untyped"}
log,ok=Open3.capture2e("lean",File.join(__dir__,"Registration.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
hash="::ActiveSupport::HashWithIndifferentAccess"
metadata="#{hash} | ::Hash[::Symbol, ::String | ::Array[::String]]"
premises={1001=>"ordinary request hash and indifferent access; test calls pass symbol hashes",
  1002=>"closed calls; no uploaded files or non-JSON values outside oauth_request_value",
  1003=>"stable metadata reads; no coercion overrides; rejected and rescue branches raise; single create! returns model",
  1004=>"enum predicates, is_a? and relation exists? return boolean",
  1005=>"standard perform_later returns job or false, perform delegates to prune_unused"}
rules={599=>[hash,1001],562=>[metadata,599,1001,1002],556=>[metadata,562],
  563=>["::Oauth::Client",556,557,1003],4=>["::oauth_request_value",1002],
  564=>["::oauth_request_value",4],565=>["bool",1004],5=>["bool",565,1004],
  559=>["(::Oauth::PruneClientsJob | false)",1005],695=>["::Integer",558,1005]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,rules:rules,premises:premises,
  withdrawal:"discard on changed input universe, calls or APIs. No fixed length, no raw parser proof."}))
apply_overlay(prior,out,a,e,d,rules)
