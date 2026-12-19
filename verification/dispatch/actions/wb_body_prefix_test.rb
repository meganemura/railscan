require "rbconfig"
require "tmpdir"
require "json"
Dir.mktmpdir do |dir|
  run=lambda do |key|
    out=dir+"/trace"
    raise unless system({"HOLD"=>key},RbConfig.ruby,File.join(__dir__,"wb_body_prefix.rb"),*ARGV,out)
    data=JSON.parse(File.read(out)).fetch("edges")
    raise unless data.size==2613
    data
  end
  base=run.call("none")
  raise unless base.count{|r|r["normal_before_body"]}==1097 && base.count{|r|r["assignment"]}==150 &&
    base.count{|r|r["at_body"]}==41
  raise if base.any?{|r|r["normal_before_body"] && (r["conditional"] || !r["target"])}
  raise if run.call("standard_yield").any?{|r|r["normal_before_body"] || r["assignment"] || r["at_body"]}
  gap=run.call("no_intervening_effect")
  raise unless gap==base.map{|r|r.except("at_body")}
  sample=base.find{|r|r["at_body"]}
  specific=run.call(sample["gap_deps"].last)
  raise unless specific==base.map{|r|r==sample ? r.except("at_body") : r}
  name=sample["name"]
  owner=sample["assignment"][1]
  withdrawn=run.call(owner+"#"+name+".return")
  base.zip(withdrawn).each do |a,b|
    affected=a["name"]==name && a["assignment"]&.at(1)==owner
    raise unless b==(affected ? a.except("at_body","gap_deps","assignment") : a)
  end
end
