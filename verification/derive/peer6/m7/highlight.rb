require_relative "mint_replay"
require_relative "overlay"
require "fileutils"
require "open3"
app,prior,out=ARGV
pins={"controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
      "controllers/concerns/set_book_leaf.rb"=>"2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6",
      "helpers/searches_helper.rb"=>"78575b595015422656676533350bd3ea91badb8d854743381fb9a1d194331a4d",
      "helpers/pages_helper.rb"=>"9fff6cfb199f740dd5d63eb7bf5d6eadadf2e2e7885a3beb9da4cf71ea8726a4",
      "views/leafables/show.html.erb"=>"839d62e3f84c563c81505030c0ec85ec41e5cfaf37caa9728060cafe9dbca4d7"}
pins.each{|f,h|pin("#{app}/app/#{f}",h)}
sites=Hash.new(0)
Dir.glob("#{app}/app/**/*").select{|f|File.file?(f)}.each do |f|
  File.binread(f).scan(/\b(?:matches_for_highlight|highlight_searched_content)\b/) do |name|
    sites[[f.delete_prefix("#{app}/app/"),name]]+=1
  end
end
raise unless sites=={["models/leaf/searchable.rb","matches_for_highlight"]=>1,
  ["helpers/searches_helper.rb","matches_for_highlight"]=>1,
  ["helpers/searches_helper.rb","highlight_searched_content"]=>1,
  ["views/leafables/show.html.erb","highlight_searched_content"]=>2}
rows=JSON.parse(pin("#{prior}/decoded.json","834cea6e9ed96a2c9f160aa89df4beab7bb3c9acaf1373dae99b4cf526024e0c"))
expected,decoded=JSON.parse(pin("#{prior}/certificate.json","2901780250d5ffad7a3f61750db1dcda1e86b8718b571a9df8bdeda12a3d5b31"))
raise unless expected==decoded
facts={888=>"::Leaf",803=>"::String?",385=>"::Array[::String]",853=>"::Array[::Regexp]"}
facts.each{|i,t|raise unless rows.fetch(i-2)["type"]==t}
premises={1001=>"fixed source inventory and dispatch; manual template lowering",
  1002=>"show after scalar find, callbacks and partials preserve @leaf",
  1003=>"simple_format returns String; sanitizer accepts nullable content",
  1004=>"search is missing or scalar String; standard present?; closed callers",
  1005=>"stock highlight; no mutation between guard and use"}
rules={846=>[facts[888],1001,1002,888],845=>[facts[803],1001,1003,803],
  847=>["::String?",1001,1004],386=>["::String",846,847,1005],
  848=>[facts[803],845,386,385,853,803]}
Dir.mkdir(out)
log,ok=Open3.capture2e("lean",File.join(__dir__,"Highlight.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
heads=facts.keys+premises.keys+rules.keys
graph=heads.map{|i|{head:i,needs:rules.fetch(i,[nil]).drop(1),current:true}}
old={boot:"17166329134",sources:pins.values}
dead=old.merge(sources:pins.values.drop(1))
batch={old:old,rules:graph,snapshots:[[old,heads],[dead,heads],[dead,[]],[old,heads-[386]]]}
file="#{out}/trace.json"
File.write(file,JSON.generate(batch))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Manifest.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx") &&
  JSON.parse(log.lines.last)==[[true,true],[false,false],[false,true],[true,false]]
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,premises:premises,facts:facts,rules:rules}))
apply_overlay(prior,out,rows,expected,decoded,rules)
