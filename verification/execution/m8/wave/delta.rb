lines=File.readlines("base.tsv",chomp:true)
header=lines.shift
rows=lines.map{_1.split("\t",-1)}
sha=File.read("HEAD").strip
changed=[]
rows.each do |r|
 r[14]=sha
 f,n=r[1].split(":")
 if %w[workspace.rb scarp_project.rb].include?(f)
  old=File.readlines("../red/main/lib/sigfactory/#{f}")[n.to_i-1]
  src=File.readlines("main/lib/sigfactory/#{f}")
  pos=src.each_index.select{src[_1]==old}.min_by{(_1+1-n.to_i).abs}
  raise old unless pos
  r[1]="#{f}:#{pos+1}"
 end
 case r[0]
 when "Assigned.concern","Results.reader"
  r[4]+=" / callback executed on each receiver before read"
  r[16]+="; wave/callback.rb 4 initialized, raw allocation nil"
 when "Scarp.literalExit","Reassigned.loose","Scarp.value"
  r[16]="wave/gate.rb: unique literal exemption, four paths, call lines preserved"
  r[4]+=" / loose hold exemption only for unique independent literal"
 when "Plain.cache","Plain.objectMixin"
  r[16]+="; wave/plain_shadow_test.rb and two CLI probes"
 when "Results.ivar","Steep.value"
  r[12]="yes"
  r[13]+="; break string vs nil through local.itself (default pipeline)"
  r[16]+="; wave/loop.rb"
  r[17]="counterexample"
 else next
 end
 changed<<r
end
r=rows.find{_1.first=="Steep.value"}.dup
r[0,2]=["Plain.shadows","plain_shadows.rb:212"]
r[3,3]=["dispatch","complete owner and selector discovery including dynamic aliases","withhold affected inherited call"]
r[11,3]=["no","unknown","not established"]
r[15,7]=["-","wave/main/test/plain_shadow_test.rb 1/29, probe and variant","probe-only","r341","M8.Plain.shadows","withdraw on unknown owner or selector","-"]
rows<<r
changed<<r
raise unless rows.map(&:first).uniq.size==341 && rows.all?{_1.size==22}
{"../ledger.tsv"=>rows,"changed.tsv"=>changed}.each{|path,rs|File.open(path,"w"){|f|f.puts header;rs.each{|row|f.puts row.join("\t")}}}
p rows.group_by{_1[17]}.transform_values(&:size)
