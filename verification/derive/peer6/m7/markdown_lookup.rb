require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
"lib/rails_ext/action_text_tag_helper.rb"=>"9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b",
"lib/rails_ext/action_text_has_markdown.rb"=>"98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc",
"app/controllers/action_text/markdown/uploads_controller.rb"=>"cb85f54e055402fdaccecab530dc03c5711c984d9a458203fb25ba71a9063c7c",
"app/views/pages/_form.html.erb"=>"bd8f9cd94d5beac67d050820522e897d128fd5452d41e990e8f2e4c512a421a0",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","d57e6b23a69e4af4bce6a5ee8782fc1cdbf84bb4cacfb85575a022635af82990"))
e,d=JSON.parse(pin("#{prior}/certificate.json","0cec2a89413393105443d14023673dc0082d75958810d4030d29a4baec6c2dc6"))
raise unless e==d && a.fetch(766)["type"]=="::ActionText::Markdown"
log,ok=Open3.capture2e("lean",File.join(__dir__,"MarkdownLookup.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={33=>[":body",1001],35=>["bool",1001],
  31=>["::Symbol | ::String | nil",60,1002],
  32=>["::ActionText::Markdown?",33,768,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"only Page.has_markdown :body; Rails strict_loading_by_default boolean",
  1002=>"form symbol plus ordinary scalar upload attribute string or omitted; excludes structured request values",
  1003=>"closed reflected Markdown association inventory, matching name dispatches Page#body; other receivers miss"},
  withdrawal:"drop input 31 on nested parameter; invalidate on macro, reflection, getter, boot or dispatch change; manual translation"}))
apply_overlay(prior,out,a,e,d,rules)
