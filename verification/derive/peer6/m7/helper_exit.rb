require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/application_controller.rb"=>"f0da5cb6ef35709d5d8bc3c34a54b148a46772ffdd5e5b428b50c453d8cafd5f",
"app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","53106075f0e1d442c548b98eec080bbe3f044511ec994e573e66fdccbc256eda"))
e,d=JSON.parse(pin("#{prior}/certificate.json","5e37fa545c3a074cc717dcc58185be3b805d73914e8a5c5b40aada1b78aa5325"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"HelperExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
names=File.read("#{app}/app/controllers/concerns/authentication.rb").scan(/^ +helper_method (.+)$/).flatten
raise unless names.one?
idx=a.to_h{|r|[r.fetch("key"),r]}
rules={}
names.first.split(", ").each do |sym|
  raise unless sym.match?(/\A:\w+\??\z/)
  name=sym.delete_prefix(":")
  src,dst=["::Authentication","::ApplicationController::HelperMethods"].map do |owner|
    idx.fetch([owner,"false",name,"return"])
  end
  type=src.fetch("decoded")
  raise if type.include?("untyped")
  next if dst.fetch("decoded")==type
  raise unless dst["decoded"]=="untyped"
  rules[dst.fetch("line")]=[type,src.fetch("line"),1001]
end
raise unless rules.keys.sort==[94,100,103]
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"fixed helper_method forwarding to the named Authentication controller methods on every normal return"},
  withdrawal:"invalidate on helper or controller overrides, boot, target contract or dispatch changes; argument acceptance not derived"}))
apply_overlay(prior,out,a,e,d,rules)
