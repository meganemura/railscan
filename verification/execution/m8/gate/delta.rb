lines=File.readlines("base.tsv",chomp:true)
header=lines.shift
rows=lines.map{_1.split("\t",-1)}
sha=File.read("HEAD").strip
changed=[]
rows.each do |r|
 r[14]=sha
 f,n=r[1].split(":")
 if %w[project.rb results.rb scarp_project.rb].include?(f)
  old=File.readlines("../pin/main/lib/sigfactory/#{f}")[n.to_i-1]
  src=File.readlines("main/lib/sigfactory/#{f}")
  pos=src.each_index.select{src[_1]==old}.min_by{(_1+1-n.to_i).abs}
  raise r.first unless pos
  r[1]="#{f}:#{pos+1}"
 end
 case r.first
 when "Steep.value","Results.ivar","Parameters.private"
  r[12,2]=["yes","while.itself withheld; each break still Array vs nil or String"]
  r[16,2]=["gate/break.rb, input.rb, forward.rb","counterexample"]
 when "Scarp.value","Results.union","Results.tail","Results.return","Results.reader","Steep.hash"
  r[4]+=" / partial exits, including forwarded breaks, accounted for"
  r[16]+="; gate/forward.rb (plain only, external checker not run)"
 else next
 end
 changed<<r
end
def add(rows,changed,id,src,loc,pre,out,proof,probe)
 r=rows.find{_1.first==src}.dup
 r[0,2]=[id,loc]
 r[2]="pending"
 r[6,5]=["unknown"]*5
 r[4,2]=[pre,out]
 r[11,11]=["no","unknown","finite checks only",r[14],proof,probe,"probe-only","r#{rows.size+1}","M8.#{id}","withdraw on untracked writes, transfers or changed dispatch","-"]
 rows<<r
 changed<<r
end
add(rows,changed,"Results.integerMemo","Results.ivar","results.rb:415","whole integer memo, old value limited to nil or Integer","Integer","Exit.intMemo","gate/memo.rb")
add(rows,changed,"Results.partialExit","Steep.value","project.rb:2138","all possible exits represented, loop break values included","withhold partial result","Block.firstBreak","gate/break.rb")
rows.last[12,2]=["yes","iterator break omitted"]
rows.last[17]="counterexample"
add(rows,changed,"Parameters.loop","Parameters.private","project.rb:1477","accurate loop dependence and argument locations","withhold affected argument","-","gate/input.rb")
rows.last[12,2]=["yes","iterator break argument inferred Array"]
rows.last[17]="counterexample"
raise unless rows.map(&:first).uniq.size==345 && rows.all?{_1.size==22}
{"../ledger.tsv"=>rows,"changed.tsv"=>changed}.each{|path,rs|File.open(path,"w"){|f|f.puts header;rs.each{|row|f.puts row.join("\t")}}}
p rows.group_by{_1[17]}.transform_values(&:size)
