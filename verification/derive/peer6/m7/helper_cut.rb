require_relative "forward_catalog"
packets,poly,yields,out=ARGV
data=JSON.parse(pin(packets,"294baaa42d174678fdb0fae191628299bb1a6750e10a5dcefa82bdae9c5a8ec1"))
pin("#{poly}/certificate.json","350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e")
pin("#{yields}/certificate.json","28b355cf927482fe1577ee3e3e23976376fa209a9ea49da3b483d322eacf2338")
Dir.mkdir(out)
trials=8.times.flat_map do |mask|
  data.slice(mask[1]==1 ? 52 : 26,26).map do |p|
    packet=JSON.parse(JSON.generate(p))
    packet["lookup"]["contexts"]=[] if mask[0]==0 && packet["caller"]["owners"].empty?
    packet["yieldSite"]["path"]["defaultBuilder"]=false if mask[2]==0
    packet
  end
end
path="#{out}/packets.json"
File.write(path,JSON.generate(trials))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.dirname(File.absolute_path(packets))},"lean","--run","#{__dir__}/HelperBind.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
results=JSON.parse(log.lines.last).each_slice(26).to_a
p results.map{|a|a.count(true)}
raise unless results.map{|a|a.count(true)}==[13,14,22,23,16,17,25,26]
results.each_with_index do |flags,mask|
  3.times do |bit|
    more=results.fetch(mask | (1<<bit))
    raise if flags.zip(more).any?{|a,b|a && !b}
  end
end
File.write("#{out}/accepted.json",JSON.generate(results))
# Only the builder premise changes the callee contract.
FileUtils.cp_r("#{yields}/sig",out)
links=JSON.parse(pin("#{yields}/links.json","2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"))
cut=links.select{|key,row|row.fetch("path").fetch("site")=="form"}
raise unless cut.size==15
cut.each do |key,row|
  file="#{out}/sig/#{key.first}"
  text=File.read(file)
  raise unless text.scan(row["newLine"]).one? && text.sub!(row["newLine"],row["oldLine"])
  File.write(file,text)
  members=RBS::Parser.parse_signature(text).last.select{|d|d.name.to_s==key[1]}.flat_map(&:members)
  raise unless members.one?{|m|m.location.source==row["oldLine"]}
end
old=JSON.load_file("#{poly}/certificate.json").first
expected,decoded=JSON.load_file("#{yields}/certificate.json")
expected.each_with_index do |entry,i|
  key=JSON.parse(entry["key"])
  next unless cut.any?{|k,_|k==key}
  expected[i]=old.fetch(i)
  members=RBS::Parser.parse_signature(File.read("#{out}/sig/#{key.first}")).last.select{|d|d.name.to_s==key[1]}.flat_map(&:members)
  hit=members.grep(RBS::AST::Members::MethodDefinition).find{|m|m.name.to_s==key.last}
  decoded[i]["branches"]=branches(hit)
end
raise unless expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
