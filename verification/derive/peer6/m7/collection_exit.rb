require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"models/oauth/client"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
      "models/oauth/refresh_token"=>"57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88",
      "models/account"=>"b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc",
      "models/oauth/access_token"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef",
      "controllers/oauth/authorizations_controller"=>"9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
      "controllers/oauth/tokens_controller"=>"4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76",
      "controllers/accounts/outside_apps/trusts_controller"=>"827da1c321f7543dfd7c676288e075d080ef39e299dd00a504cc6205b1783787",
      "controllers/users/connected_apps_controller"=>"4d7429a7b7822470b3b7b998b254e7cc3e2fec4cbb125b6677697d58920bf4bf",
      "controllers/concerns/user_scoped"=>"76656c472bb23df1c53e5f44f30249c7536c3c5d5f578fd7943a2652adeed4dd",
      "models/concerns/authorization"=>"b5a7ddd29d6d36844324a5f4f498cecedde9292ee3ff48aaf39b6214198987c0"}
pins.each{|f,h|pin("#{app}/app/#{f}.rb",h)}
pin("#{app}/db/schema.rb","2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408")
a=JSON.parse(pin("#{prior}/decoded.json","a63e6c9cef1e6338f3cfdd9fd67ae85145db02447271042a4a30ed162b14ae5b"))
e,d=JSON.parse(pin("#{prior}/certificate.json","3af767d26a461a7295fb29a92fb2a67530acfd15639799c566a1882eabdb1299"))
raise unless e==d
facts={718=>"::Integer",920=>"::User",552=>"bool",555=>"::Oauth::Client | nil",572=>"::Oauth::Client?"}
facts.each{|i,t|raise unless a.fetch(i-2)["type"]==t}
def collection(prior,name)
  client=RBS::Parser.parse_signature(File.read("#{prior}/sig/oauth/client.rbs")).last.first
  m=client.members.grep(RBS::AST::Members::MethodDefinition).select{|x|x.kind==:instance && x.name==name}
  raise unless m.one? && m.first.overloads.one?
  proxy=m.first.overloads.first.method_type.type.return_type.to_s
  path="oauth/"+name.to_s.delete_suffix("s")
  decls=RBS::Parser.parse_signature(File.read("#{prior}/sig/#{path}.rbs")).last
  pclass=decls.find{|c|c.name.to_s==proxy}
  where=pclass.members.grep(RBS::AST::Members::MethodDefinition).find{|x|x.name==:where}
  returns=where.overloads.map{|o|o.method_type.type.return_type.to_s}.uniq.grep(/::ActiveRecord_Relation$/)
  raise unless returns==[proxy.sub(/Associations_CollectionProxy$/,"Relation")]
  "#{proxy} | #{returns.first}"
end
log,ok=Open3.capture2e("lean",File.join(__dir__,"CollectionExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={510=>["::Oauth::Client?",555,572],2=>["::Oauth::Client",510,451,1001],3=>["bool",552,2],
  529=>["::User",920,1002],543=>[collection(prior,:authorization_codes),529,1003],
  544=>[collection(prior,:refresh_tokens),529,1003],545=>["::Integer?",543,544,718,1004],
  528=>["::Integer?",545],530=>["::Integer?",545]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,facts:facts,
  premises:{1001=>"closed single client lookups, stable repeated reads and guards, no array ids",
  1002=>"current-user callback, single user id, same receiver, ordinary fixtures",
  1003=>"two private invocations, fixed association and where dispatch, family_id string",
  1004=>"transaction commit passes last update count or rollback nil; no nonlocal returns"},
  withdrawal:"drop overlay on changed boot, caller or dispatch; manual mapping"}))
apply_overlay(prior,out,a,e,d,rules)
