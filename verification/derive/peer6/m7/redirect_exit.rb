require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/oauth/client.rb"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","07501fc1cd6d71347c95d1c884afcd014c73bfcfbdfea827df6cf3c6b2d7fc78"))
e,d=JSON.parse(pin("#{prior}/certificate.json","173e31fe3f5236fb6b710aa0349b2b30728fedb5535d427eaf25464e934d6ce8"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"RedirectExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={560=>["Input",1001],561=>["(Input | ::String | nil)",560,1002],538=>["::String?",561,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"Input < ::_ToStr per URI.parse contract; not proof of external argument compliance",
  1002=>"standard host String/nil; non-web scheme returns original input; ordinary dispatch",
  1003=>"validated non-empty String URI array, stable until first read; no bypass writes"},
  withdrawal:"invalidate on API, source, dispatch or validation change; also revisit home slot 533"}))
apply_overlay(prior,out,a,e,d,rules,binders:{560=>"[Input < ::_ToStr]"})
