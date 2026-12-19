require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/helpers/application_helper.rb"=>"85672ed46b25ef6a22bf59e90b9a1feeeb5e3cfa910df1823463a0a36e16dfdc",
"app/helpers/arrangement_helper.rb"=>"4671dac419ac748c5397855bfe9799688f9d2f05b6215abea3124bef196a8675",
"app/helpers/books/editing_helper.rb"=>"2bd98ab249ee5dc75ad39a191589f45fe1ebe135be7b2bddc133b9cf5ff74391",
"app/helpers/forms_helper.rb"=>"f16c1688c2f9903bc5c7b08b823faccc13b701b0b381e59d3bd55193e6e8be67",
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/controllers/concerns/set_book_leaf.rb"=>"2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6",
"app/views/books/show.html.erb"=>"4e20c1610c6e59099a0e607631d63d124d6e3ab3971d07ccd0d425bc85961986",
"app/views/leaves/_header.html.erb"=>"3a45045ba9ce62aad2021b8bdad1e822ae36bc8132f800da982014d34ec43b5f",
"app/views/pages/edit.html.erb"=>"2e8438160d19905b40a1de2ba269e4be5860fda319f370e957b0c0b8f3e32445",
"app/views/pictures/edit.html.erb"=>"7f894f42b392609ce41d69da4f4474901933c8eb33b43a15e0e892d57b88a69d",
"app/views/sections/edit.html.erb"=>"0440d62a143d91cc31d1f4834bc4aff8fb894977d224ff300f41a2387cf3c787",
"app/views/sessions/transfers/show.html.erb"=>"68e3aa1e62edf77e44f9f92d4e7d2d1fbad29987f438f7470fb6f2c8f0dccd9d",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","b01f72675f4882bd88a983923768a15313b0ed88fa057ce5c93bb2cc56bc1973"))
e,d=JSON.parse(pin("#{prior}/certificate.json","1cb3a7433ac3ceb232402e8d80f9f0c77a268affcb7fb5c27cbc1086befb1d29"))
raise unless e==d
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "DefinedField"=>"824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/KeywordBound.lean",tmp)
  [*models.keys,"KeywordBound"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
html="::ActiveSupport::SafeBuffer"
rules={105=>[html,1001],107=>["::String",1002],108=>["::Book",1002],109=>[html,1001],
  184=>["bool",1003],185=>["::Leaf",1003],186=>["::String",1004],
  330=>[":put",1005],331=>["::String",1005]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,models:models,
  premises:{1001=>"tag style/div normal SafeBuffer, no non-local block exits",
  1002=>"show book single lookup; only class string enters anonymous keyword rest",
  1003=>"single-id active leaf, unchanged view ivar and boolean literals",
  1004=>"ordinary HTML partial render returns String",
  1005=>"only method: :put at input, internal data hash excluded from rest input, no-block form_with returns String"},
  withdrawal:"recheck template inventory, overlays, callbacks, API and dispatch changes; manual IR and keyword conversion"}))
apply_overlay(prior,out,a,e,d,rules)
