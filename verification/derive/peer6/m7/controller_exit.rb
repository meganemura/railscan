require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/controllers/books/bookmarks_controller.rb"=>"811a3f55b189ee09924971dbab6c3e8d0af24906974e3f3514c0b9d443403c2a",
"app/controllers/pages_controller.rb"=>"e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2",
"app/controllers/oauth/authorizations_controller.rb"=>"9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
"app/controllers/users/api_tokens_controller.rb"=>"5597bf358f0224a53ae82919b01570979e14d0f9706c372e367b28335c9ada26",
"app/models/oauth/error.rb"=>"3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072",
"app/models/oauth/authorization_code.rb"=>"dc9977c8c5133f0c2e371395c336ebd0c0fdde411beb7721e44dbfb6942af4a1",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","f35cfd817b32c8b7c1e7700025aa27375adcad61b3d485590944c139d70c1ea9"))
e,d=JSON.parse(pin("#{prior}/certificate.json","718801900c4eb157228488d648f5e5ae89b7ceb40a991d8ceb1b5d1be04c28da"))
raise unless e==d
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "Terminal"=>"f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5",
        "TailExit"=>"0115a53d393e8d1d6af276acb6613663199e2ad03c9309c1ed7dbde620aacb7c"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/ExitContract.lean",tmp)
  [*models.keys,"ExitContract"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
auth=a.fetch(124).fetch("type")
raise unless auth.start_with?("(") && auth.end_with?(")")
rules={182=>["::String?",1001],796=>["::String?",1001],
  202=>[auth.delete_suffix(")")+" | nil)",126,1002],
  503=>["bool",598,1003],508=>["::Hash[::Symbol, ::String | ::Symbol]",1004],
  506=>["::Hash[::Symbol, ::String | ::Symbol | nil]",508,1004],
  516=>["(::Integer | ::String | nil)",509,737,1005],
  519=>[a.fetch(497).fetch("type"),499,1006],921=>["::String",1007]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,models:models,
  premises:{1001=>"ordinary incoming plain cookie strings or absent; no same-request non-string overrides; delete returns old value or nil",
  1002=>"conditional skip nil or normal require_authentication",
  1003=>"boolean URL predicate and standard negation",
  1004=>"closed calls, symbol keys, error.code Symbol and raw_code String or nil",
  1005=>"all rejection and rescued error paths via 509; successful modifier assignment or nil",
  1006=>"unmodified helper_method forwarding to controller",
  1007=>"ordinary to_s, strip, presence and literal fallback"},
  withdrawal:"invalidate on caller, API, dispatch, early return, or control change; path selection manual, no source equivalence"}))
apply_overlay(prior,out,a,e,d,rules)
