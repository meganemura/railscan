require "json"
sha=File.read("HEAD").strip
lines=File.readlines("fd6a6982.tsv",chomp:true)
header=lines.shift
rows=lines.map{_1.split("\t",-1)}
base="main/lib/sigfactory"
raw=File.readlines("#{base}/contracts.json")
names=JSON.parse(raw.join).fetch("contracts")
locations=raw.each_index.select{raw[_1].start_with?('      "name": ')}
changes=[]
rows.each do |r|
 r[14]=sha
 if r[0].start_with?("Contract.")
  name=r[0].split(".",3).last
  i=r[0].split(".")[1].to_i-1
  i+=2 if i>=names.index{_1["name"].include?("record_presence:")}
  raise name unless names[i]["name"]==name
  r[0]="Contract.#{i+1}.#{name}"
  r[19]="M8.#{r[0]}" if r[19].start_with?("M8.Contract.")
  r[1]="contracts.json:#{locations.fetch(i)+1}"
  next
 end
 f,n=r[1].split(":")
 next unless %w[project.rb reassigned.rb workspace.rb scarp_project.rb].include?(f)
 old=File.readlines("../audit/main/lib/sigfactory/#{f}")[n.to_i-1]
 src=File.readlines("#{base}/#{f}")
 pos=src.each_index.select{src[_1]==old}.min_by{(_1+1-n.to_i).abs}
 raise old unless pos
 r[1]="#{f}:#{pos+1}"
 next unless %w[Steep.value Scarp.value Reassigned Scarp.literalExit Results.last].include?(r[0])
 r[16]+="; red/hash.rb, gate.rb (candidate only), literal_exit.rb"
 if r[0]=="Steep.value"
  r[12,2]=["yes","nested conditional and mutation yield String vs Integer"]
  r[17]="counterexample"
 end
 changes<<r
end
def append(rows,changes,src,id,loc,pre,out,proof,evidence)
 r=src.dup
 r[0,2]=[id,loc]
 r[4,2]=[pre,out]
 r[11,7]=["no","unknown","not established",r[14],proof,evidence,"probe-only"]
 r[18,4]=["r#{rows.size+1}","M8.#{id}","invalidate on source, owner, body, alias or checker change","-"]
 changes<<r
 rows<<r
 r
end
names.each_with_index do |s,i|
 next unless s["name"].include?("record_presence:")
 t=s["typed"].first
 src=rows.find{_1[0].include?("blank_literals:") && _1[2]==t["name"]}
 append(rows,changes,src,"Contract.#{i+1}.#{s["name"]}","contracts.json:#{locations.fetch(i)+1}",s["assumed"].join(", "),t["type"],"-","red/d2.rb Core 3 states")
end
h=append(rows,changes,rows.find{_1.first=="Steep.value"},"Steep.hash","project.rb:2057","all reachable key/value alternatives and subsequent writes checked","hash read","HashExit.preserve","red/hash.rb")
h[12,2]=["yes","conditional and later write, Integer vs String"]
h[17]="counterexample"
append(rows,changes,rows.find{_1.first=="Reassigned"},"Reassigned.loose","reassigned.rb:173","accurate write positions and complete read tracking","withhold dependent sites","-","reassigned_test.rb 11/29")
p [rows.group_by(&:first).select{|k,v|v.size>1}.keys,rows.map(&:size).tally,rows.count{_1[0].start_with?("Contract.")},names.size]
raise unless rows.map(&:first).uniq.size==rows.size && rows.all?{_1.size==22} && rows.count{_1[0].start_with?("Contract.")}==names.size
{"../ledger.tsv"=>rows,"changed.tsv"=>changes}.each{|path,rs|File.open(path,"w"){|f|f.puts header;rs.each{|r|f.puts r.join("\t")}}}
p rows.group_by{_1[17]}.transform_values(&:size)
