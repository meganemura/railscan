require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
"app/models/oauth/client_metadata_document.rb"=>"e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74",
"lib/rails_ext/action_text_markdown.rb"=>"e788e56970549cd7c45349e1c87cdccb95ca7459f07dc99ba13157ed13060293",
"config/initializers/markdown.rb"=>"071d7d254b414ab181365fa6a3c7f6ed452630450d1299962c86b10ab313aeb9",
"test/test_helpers/client_metadata_document_test_helper.rb"=>"b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","9fe3936231e57dba42085d89ae753adc86e87c62e6bf7b1ed22c0c05b7e8afaa"))
e,d=JSON.parse(pin("#{prior}/certificate.json","9331f46bdc46f0b7f2472c5c8835dca39d2c5403555ff909ff437f9770409d56"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"SharedWriter.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
def arms(t)
  t.is_a?(RBS::Types::Union) ? t.types.flat_map{|x|arms(x)} : [t.to_s]
end
get=->(i){a.fetch(i-2).fetch("type")}
rules={}
[[36,40,42,41,[37]],[579,594,596,595,[580]],[777,788,777,788,[778,789]]].each do |left,right,input,output,targets|
  bound=arms(RBS::Parser.parse_type(get[input]))
  raise unless bound==arms(RBS::Parser.parse_type(get[output])) && !bound.include?("untyped")
  [left,right].each{|i|raise unless (bound-arms(RBS::Parser.parse_type(get[i]))).empty?}
  targets.each do |i|
    deps=[left,right,input,output,1001].uniq
    rules[i]=[get[output],*deps]
    rules[i+1]=[get[input],*deps]
  end
end
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"standard cattr/mattr shared cell, initial value fits both readers, all writes including proxies preserve both bounds, no overriding dispatch"},
  withdrawal:"invalidate on new write, changed default, alias, boot or contract; no argument domain inferred from observed values alone"}))
apply_overlay(prior,out,a,e,d,rules)
