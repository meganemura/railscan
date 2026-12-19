require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/oauth/base_controller.rb"=>"96bef6c225b05fd5eb6ee95b31f5cdd0421c4a70f35eab07fe514011ec12a34d",
"app/controllers/concerns/uploaded_files.rb"=>"6cc3e8e5fb45ef90b4093a7c40d156e84353a6d529d6fba55918d1c0c38ff838",
"app/models/oauth/mcp_server.rb"=>"07719da62b0ac9f7c509fd441cfc3942c20bc3d2982829923008e1953e0d5b49",
"config/application.rb"=>"cb75610b42ef8e1a0b1b49b7d455f6f5ed0d89e63dcb397596c9d2148f094ca5",
"test/test_helpers/oauth_test_helper.rb"=>"94145166342233d48d330b427846b3e06138b8c023e45c9c78594ac37471c7e0",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","ccc385f208e09d5c898b853a2619a850e7a0a70c0715d7c7a0910d1b7520374e"))
e,d=JSON.parse(pin("#{prior}/certificate.json","f12c0dd05f9a9d97f2d7f58a38c822f076e5d0843d6e7fbd27219d74545bf058"))
raise unless e==d
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"efadf58132b81309c9539775d9b6b4bce1d015a7a0ec124bbbcdd71ba41ea440",
        "DefinedField"=>"824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/BoolField.lean",tmp)
  [*models.keys,"BoolField"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
rules={684=>["::String",765,1001],685=>["::String?",764,1001],
  681=>["::String?",1002],682=>["bool",685,686,1003],
  520=>["bool",682,1004],521=>["::String",1005],903=>["bool",1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,models:models,
  premises:{1001=>"non-nil config URL string, secret nil/string including test restoration",
  1002=>"ordinary scalar string or omitted request field, excludes nested input",
  1003=>"standard present?, is_a? and comparison boolean on normal exits",
  1004=>"cache absent with successful boolean RHS at given fuel or already boolean, faithful lowering",
  1005=>"header assignment expression yields string RHS"},
  withdrawal:"recheck configuration writes, request shape, cache writes, API dispatch and IR changes"}))
apply_overlay(prior,out,a,e,d,rules)
