require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
"lib/rails_ext/action_text_has_markdown.rb"=>"98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","9436aaf987f95c1529f253879f7b44948d9e806b11ca569dcca338faf601741a"))
e,d=JSON.parse(pin("#{prior}/certificate.json","746cfa2a6d9eba62c78a28a2f29e272c3a79ea2db03e92949a3eced02915c965"))
raise unless e==d
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "Terminal"=>"f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5",
        "TailExit"=>"0115a53d393e8d1d6af276acb6613663199e2ad03c9309c1ed7dbde620aacb7c"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/Assign.lean",tmp)
  [*models.keys,"Assign"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
rules={769=>["Value",1001],770=>["Value",769,768,1001]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
  rules:rules,pins:pins,models:models,
  premises:{1001=>"Page has_markdown :body expansion matches Assign.body, exact dispatch, argument local, ordinary positional calls. Partial correctness only. Value must be heap-stable or preserved by both sends. No guarantee of accepting arbitrary inputs."},
  withdrawal:"Revoke both slots together on binder, expansion, dispatch, model or stability change."
}))
apply_overlay(prior,out,a,e,d,rules,binders:{769=>"[Value]"})
