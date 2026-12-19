require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/leaf/searchable.rb"=>"c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47",
"app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
"app/models/leafable.rb"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
"app/models/section.rb"=>"bae189e41c6f19ab4922b96292dc9849584c14a570c6ecb72026d11ff07d19f9",
"app/models/picture.rb"=>"ea906ca71641deb99982b83cfc0b800813a7e888f6de1cab8405e803d676d819",
"db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
"config/database.yml"=>"40f8405dfc50c37e82b21f094161f2280bedeab37341f16ec0368a8e54de2050",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","21d8223ddde52a47a2d0d02ed7529f4e7ea09763f179122d9bcc8601473510aa"))
e,d=JSON.parse(pin("#{prior}/certificate.json","5fbd9513107d87d8a959967a8e89e3539bda384f2e8c58277ebaa673a2b76be1"))
raise unless e==d && a.fetch(360)["type"]=="::String?"
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"IndexExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
n="::Integer?"
rules={391=>["::String?",362],390=>["::String?",362,1001],389=>["::String?",390,1002],
  384=>["::String | ::Integer | nil",389,1001],383=>[n,1003],
  382=>[n,383],388=>[n,383],394=>[n,383,382,1004],387=>[n,391,394]}
keys=rules.keys.to_h{|id|[a.fetch(id-2).fetch("key"),id]}
rows=log.lines.grep(/^::/).map{|line|line.chomp.split("\t")}
raise unless rows.map{|r|r.take(4)}.sort==keys.keys.sort
rows.each do |row|
  rule=rules.fetch(keys.fetch(row.take(4)))
  raise unless row.size==6 && row[4]==rule.first
  rule[0]=row[4]
end
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"closed callback and reindex call graph, persisted integer ids and nullable string titles",
  1002=>"ordinary html_safe? and FullSanitizer String/nil on normal exit",
  1003=>"SQLite raw changes integer and standard Integer#nonzero?",
  1004=>"transaction forwards unless result or nil on rollback; no nonlocal escape"},
  withdrawal:"invalidate on schema, callers, adapter, dispatch or body change; manual IR mapping"}))
apply_overlay(prior,out,a,e,d,rules)
