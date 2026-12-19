require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/helpers/books_helper.rb"=>"32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f",
"app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
"app/views/books/_create_buttons.html.erb"=>"c9eac705d13d9dc680ef00d187b8e2fd236260e1aacf154e41ea0b301c0b330b",
"app/views/books/show.html.erb"=>"4e20c1610c6e59099a0e607631d63d124d6e3ab3971d07ccd0d425bc85961986",
"app/views/books/index.json.jbuilder"=>"45fbf72260d75842144882e517cf199e990218e18a66bdc1b4276e3c1d9f9b63",
"app/views/books/manifests/show.json.jbuilder"=>"2a971fa4203175d18abdad0959a0ff34663da254575e6bd7b1cabd4dd223c1fd",
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/controllers/books/manifests_controller.rb"=>"45e6be3ab087cc2fe10e629b4004f1d1a2371bda6f053c740689596db579421f",
"app/controllers/concerns/book_scoped.rb"=>"dc1aeca174100c0bd9ebbe2cedc7362769d8eb7d0e470fe433e2ec88ddeff8a2",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","4f07ba1844b9e6a4130aa412b647535d34e5eb73f552facc83cefcde29c195c9"))
e,d=JSON.parse(pin("#{prior}/certificate.json","402012d2d6810a91fe6ae1c23c1fc338735541ad439f1acc13aed670caaa2564"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"ViewExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
html="::ActiveSupport::SafeBuffer"
rules={217=>["::Book",1001],218=>["singleton(::Page) | singleton(::Picture) | singleton(::Section)",1001],
  219=>[html,1002],221=>[html,1002],222=>["::Book",1001],
  912=>["::Book",222,1001],913=>["bool",916,911,1003],223=>["bool",137,116,913,1003],
  224=>["bool",230,234,1001],225=>["::String",1001],
  226=>["{ controller: ::String, action: ::String }?",1004],
  227=>["::Leaf::ActiveRecord_Relation",1005],228=>["#{html}?",1002,1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"closed template and helper calls; single Book lookups, Book iteration, literal keys, hotkey defaults",
  1002=>"ordinary button_to/tag.ol/link_to safe buffer on normal return, no block escape",
  1003=>"stable Current.user on signed-in path; User dispatch; boolean negation and Set membership",
  1004=>"guard miss nil; hit literal string record or link; standard interpolation",
  1005=>"show ivar unchanged after active.with_leafables.positioned; fixed Leaf relation scopes"},
  withdrawal:"invalidate on source, callers, callbacks, scope or helper dispatch change; manual IR mapping"}))
apply_overlay(prior,out,a,e,d,rules)
