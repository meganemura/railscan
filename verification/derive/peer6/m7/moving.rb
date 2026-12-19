require_relative "mint_replay"
require_relative "overlay"
require "fileutils"
require "open3"
prior,out=ARGV
a=JSON.parse(pin("#{prior}/decoded.json","05381a405a3bdc3da81e735baecc779ebc51794b54a8e96a9972ea1287b3b574"))
e,d=JSON.parse(pin("#{prior}/certificate.json","1c30d833f140ef0116526bac1390f174c814bf6e995e6d1b115c203226318c44"))
raise unless e==d && [814,818].all?{|i|a.fetch(i-2)["type"]=="::Array[::Leaf]"}
log,ok=Open3.capture2e("lean",File.join(__dir__,"Moving.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
Dir.mkdir(out)
tmp="#{out}/held"
Dir.mkdir(tmp)
apply_overlay(prior,tmp,a,e,d,{814=>["untyped"]},withdraw:[814])
ty="::Array[self | ::Leaf]"
rules={814=>[ty,818,:fresh_splat,:receiver_identity]}
apply_overlay(tmp,out,a,e,d,rules)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,
  replaces:"position.rb 814 only; supersede Leaf-only array assumption at this site",
  requires:"same body, closed calls to private helper, tail 818, no intervening mutation",
  limitation:"element bound at entry, not mutable array subtyping or permission for arbitrary writes"}))
