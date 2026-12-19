require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/oauth/client.rb"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
"app/controllers/oauth/clients_controller.rb"=>"75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd",
"app/controllers/oauth/authorizations_controller.rb"=>"9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
"db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","e110a241dffd56ef983eecafd8893d240fa471530cd87715c683097eab33e526"))
e,d=JSON.parse(pin("#{prior}/certificate.json","fc1a0d24d73b2413df42a67ebf5b5d9a47dd88ed64dab99c90309acda1e2bb32"))
raise unless e==d
pin("#{prior}/sig/oauth_request_value.rbs","bb8c32dacaeca9395474d281ba604386c5060ef13c4bc76a56c50ce0e334d6e9")
pin("#{prior}/sig/oauth_json_value.rbs","e32ffdbe0195a389f2d73b85e6e1ddfa977c25d12a48cbae562d84010f6c109e")
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "DefinedField"=>"824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/UriPair.lean",tmp)
  FileUtils.cp("#{__dir__}/BoolField.lean",tmp)
  [*models.keys,"BoolField","UriPair"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
rules={539=>["::oauth_request_value",1001],548=>["::oauth_request_value",539],
  546=>["::oauth_json_value",1002],549=>["::String",546,547,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,models:models,
  premises:{1001=>"standard non-file request values, scalar/Parameters/nested arrays; closed sends",
  1002=>"ordinary JSON attribute writes only; covers rejected elements before validation",
  1003=>"all? succeeded, truthy predicate implies String, validated element inventory unchanged"},
  withdrawal:"invalidate on validation bypass, alias writes, input parser or dispatch changes. Model checks local steps only."}))
apply_overlay(prior,out,a,e,d,rules)
