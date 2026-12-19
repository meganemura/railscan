require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/users/profiles_controller.rb"=>"483292b97a91d2f9c8a2f26cfbc8f1a1a2f31ab6da229cc5bb84251cdfabb137",
"app/controllers/users/api_tokens_controller.rb"=>"5597bf358f0224a53ae82919b01570979e14d0f9706c372e367b28335c9ada26",
"app/controllers/first_runs_controller.rb"=>"5a044269c7840294e382478d4101b4f5fa48695c6ad924fc3fb5b3d29d8d7055",
"app/controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
"app/models/oauth/access_token.rb"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef",
"app/models/first_run.rb"=>"187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944",
"app/models/edit.rb"=>"82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0",
"app/models/leafable.rb"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
"app/models/api_token.rb"=>"b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8",
"app/models/book.rb"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
"app/models/demo_content.rb"=>"e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756",
"test/models/first_run_test.rb"=>"2355c0a7fa2565374b972fab5fe01bdbf1b680dcb0ef6387295316a763826df9",
"test/models/api_token_test.rb"=>"c31f4964dc3c4c174267479d0bc7fc70164e8c0c3539c2accaf4265d1dc461b0",
"test/integration/read_only_token_access_test.rb"=>"52720ad8ce1f47968c152ec483ac70d2184d54fc68c398b9e2372e576385a595",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "yaml"
Dir.chdir(app) do
  files=Dir["app/assets/markdown/demo/*.md"]
  raise unless files.size==14
  files.each do |file|
    pins[file]=Digest::SHA256.file(file).hexdigest
    raise unless YAML.safe_load(File.read(file).split(/^---\s*$/,3)[1]).fetch("title").is_a?(String)
  end
end
a=JSON.parse(pin("#{prior}/decoded.json","f44248efc08ae6cb34cf375ff38349bbfc99b3dc62db58a2d351b3098f990aab"))
e,d=JSON.parse(pin("#{prior}/certificate.json","443d57938d2f2a679dae29e1c4aea80376c7500caffb7e793d89ad12487e7709"))
raise unless e==d
get=->(n){a.fetch(n-2).fetch("type")}
rules={88=>[get[921],921,1001],156=>[get[419],419,1002],
  325=>["::ActionController::Parameters | { name: ::String, email_address: ::String, password: ::String }",329,1003],
  281=>["(::Page | ::Picture | ::Section | false | nil)",1004],
  427=>["(true | ::String)",1005],931=>["(::Integer | ::String | true)",929,1005],
  459=>["::Integer?",1006]}
routes={88=>[[get[921]],["::String"]],156=>[[get[419]],[get[419]]],
  325=>[[get[329]],["{ name: ::String, email_address: ::String, password: ::String }"]],
  281=>[["nil"],["::Page","::Section","::Picture"],["false"]],
  427=>[["::String"],["::String"],["true"],["::String"]],
  931=>[["::Integer"],["::String"],["true","::String"],["true","::String"]],
  459=>[["nil"],["::Integer"],["nil"]]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,routes:routes,
  premises:{1001=>"association forwards string name, fixture strings",
  1002=>"ordinary form titles and symbol title hashes, demo parser agrees with YAML titles; no other keys",
  1003=>"permitted controller params or explicit three-field test hashes",
  1004=>"declared delegated types, absent receiver or destroy returns self or false",
  1005=>"Rails respond_to forwards render String, redirect status Integer or head true; RecordNotUnique uses same error helper",
  1006=>"transaction returns nil for rollback/skipped update or update_all count"},
  withdrawal:"invalidate on other formats, callbacks, rescue, inputs or dispatch changes; manual route enumeration"}))
apply_overlay(prior,out,a,e,d,rules)
require_relative "check_branch_cover"
check_branch_cover(a,routes,out)
