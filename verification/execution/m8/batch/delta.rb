lines=File.readlines("base.tsv",chomp:true)
header=lines.shift
rows=lines.map{_1.split("\t",-1)}
sha=File.read("HEAD").strip
changed=[]
rows.each do |r|
 r[14]=sha
 f,n=r[1].split(":")
 if %w[project.rb reassigned.rb scarp_project.rb facts.rb reflect.rb].include?(f)
  old=File.readlines("../gate/main/lib/sigfactory/#{f}")[n.to_i-1]
  src=File.readlines("main/lib/sigfactory/#{f}")
  pos=src.each_index.select{src[_1]==old}.min_by{(_1+1-n.to_i).abs}
  r[1]="#{f}:#{pos+1}" if pos
  raise r.first unless pos || r.first=="Steep.hash"
 end
 case r.first
 when "scope"
  r[12,2]=["unknown","empty splats now withheld"]
  r[16,2]=["batch/scope.rb 22 cases, reflect.rb","probe-only"]
 when "scope.extension","query.forward","query.grouped"
  r[16]+="; batch/scope.rb chained relation checks"
 when "Steep.hash"
  r[1]="project.rb:2296"
  r[12,2]=["unknown","conditional and subsequent write now withheld with Steep"]
  r[16,2]=["batch/hash.rb Steep","probe-only"]
 when "Scarp.value"
  r[12,2]=["yes","conditional local hash returns String despite Integer"]
  r[16,2]=["batch/hash.rb Scarp 0.3.2","counterexample"]
 when "Reassigned.loose","Reassigned","Parameters.private","Results.integerMemo","Results.ivar","Steep.value"
  r[16]+="; batch/hash.rb and reassigned_test.rb"
 else next
 end
 changed<<r
end
def add(rows,changed,id,src,loc,pre,out,probe)
 r=rows.find{_1.first==src}.dup
 r[0,3]=[id,loc,"pending"]
 r[4,7]=[pre,out,*(["unknown"]*5)]
 r[11,11]=["no","unknown","finite checks only",r[14],"-",probe,"probe-only","r#{rows.size+1}","M8.#{id}","withdraw on untracked mutation, lost branch or redefinition","-"]
 rows<<r
 changed<<r
end
add(rows,changed,"Scarp.hashInput","Parameters.private","scarp_project.rb:163","every nested hash argument covered including keywords","hold nonliteral hashes","batch/main/test/project_results_test.rb 1/3")
add(rows,changed,"Scarp.hashLocal","Reassigned.loose","scarp_project.rb:475","all component types and aliases accounted for","hold loose reads","batch/hash.rb")
rows.last[12,2]=["yes","conditional branch missed"]
rows.last[17]="counterexample"
raise unless rows.map(&:first).uniq.size==347 && rows.all?{_1.size==22}
{"../ledger.tsv"=>rows,"changed.tsv"=>changed}.each{|path,rs|File.open(path,"w"){|f|f.puts header;rs.each{|row|f.puts row.join("\t")}}}
p rows.group_by{_1[17]}.transform_values(&:size)
