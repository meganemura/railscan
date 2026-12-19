require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
"app/models/concerns/positionable.rb"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a",
"app/models/leaf/searchable.rb"=>"c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47",
"app/models/book/accessable.rb"=>"918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515",
"app/models/book.rb"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
"app/models/access.rb"=>"ab89a3f58ee0cee17cba991f0b0b3cd086bf4ebf8d37d5d238c45a745f57aa05",
"app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
"app/models/user/role.rb"=>"dc275166c19a15444938fe90c21cc2dd6b661e2d2a9bb6a5282f7ed88c75266a",
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/views/books/_form.json.jbuilder"=>"efc6a8c29c9f7f043189ae242c79e902ccad1e721d1b29fe9e15c9c84c0d8d7d",
"app/views/books/accesses/_access.html.erb"=>"5d3fc9030cbf0b96b9c4de4368cfb0f2c8de9b34f35ee1cbcb969b3ada578a44",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","f88b73cdbfb5b5674806a580e64ce4452b5e083534c07a3ba8274847390317d8"))
e,d=JSON.parse(pin("#{prior}/certificate.json","b2288baeb8348a6b8156ae7cdba11cf04778e1ba7d91f9b41742db976e472c55"))
raise unless e==d && a.fetch(385)["type"]=="::Integer?"
log,ok=Open3.capture2e("lean",File.join(__dir__,"RelationPath.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
args=File.read("#{app}/app/models/leaf.rb").scan(/^ +positioned_within (:\w+), association: (:\w+), filter: (:\w+)$/)
raise unless args==[[":book",":leaves",":active"]]
parent,assoc,filter=args.first
lr="::Leaf::ActiveRecord_Relation"
br="::Book::ActiveRecord_Relation"
rules={831=>[assoc,1001],832=>[filter,1001],833=>[parent,1001],
  359=>["::Book?",833,1002],356=>[lr,359,831,832,1002],358=>[lr,356,1002],
  397=>["::Array[::Integer?]",387,1003],164=>["::User?",1004],160=>["::User?",164,1004],
  163=>["bool?",159,164,1005],167=>["::User",1004],176=>["::User?",1004],
  178=>["::User?",1004],177=>[br,178,1006],175=>[br,176,177,1006]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"single macro expansion and literal symbol capture, no method replacement",
  1002=>"nullable book association; leaves proxy; active, positioned and excluding preserve Leaf relation on normal paths",
  1003=>"all.map(&:reindex) sends to Leaf elements, no escaping control",
  1004=>"Current.user nullable, User.active view elements, only fixture users or nil as explicit arguments",
  1005=>"enum predicates boolean, safe navigation preserves nil",
  1006=>"User books and Book published, compatible or and distinct; inner call re-reads Current.user; nil receiver may raise"},
  withdrawal:"invalidate on new calls, altered macro, scope or dispatch; path extraction and arguments are premises"}))
apply_overlay(prior,out,a,e,d,rules)
