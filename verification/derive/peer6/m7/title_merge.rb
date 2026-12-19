require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
"app/controllers/pages_controller.rb"=>"e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2",
"app/models/book.rb"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
"app/models/leaf/editable.rb"=>"f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "tmpdir"
a=JSON.parse(pin("#{prior}/decoded.json","5833c275ba60a87ccc1d49a9a1d851b2c56fcba03da1d2e5f586c83aac35b827"))
e,d=JSON.parse(pin("#{prior}/certificate.json","dd7f18d545ffd1b819770dbab127882681a1af8e641acf2690938b9fd7537322"))
raise unless e==d
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "DefinedField"=>"824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/#{name}.lean",sha))}
  FileUtils.cp("#{__dir__}/TitleMerge.lean",tmp)
  [*models.keys,"TitleMerge"].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
  end
end
old="::Hash[::Symbol | ::String, ::String?]"
fresh="::Hash[::Symbol | ::String, ::String | ::Integer | ::Float | bool | nil]"
rules={419=>[fresh,416,795,1001],156=>[fresh,419,1002],366=>[fresh,419,1002],
       373=>[fresh,366],376=>[fresh,366]}
raise unless a.select{|r|r["type"]==old}.map{|r|r["line"]}.sort==rules.keys.sort
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,models:models,
  supersedes:rules.transform_values{old},
  premises:{1001=>"ordinary JSON/form scalar title or omission, no uploads or special coercions. Symbol default and permitted string key coexist. Body.num models integers only; Float uses separate API premise",
  1002=>"existing demo and test string title calls plus non-mutating forwarding, database casting and update contracts independently required"},
  withdrawal:"drop old 156 equality certificate outside its string-only domain; invalidate on parser, callback, merge or conversion change"}))
apply_overlay(prior,out,a,e,d,rules,replace_from:rules.transform_values{old})
