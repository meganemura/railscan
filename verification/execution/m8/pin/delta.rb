lines=File.readlines("base.tsv",chomp:true)
head=lines.shift
rows=lines.map{_1.split("\t",-1)}
sha=File.read("HEAD").strip
changed=[]
rows.each do |r|
 r[14]=sha
 f,n=r[1].split(":")
 if %w[assigned.rb reflect.rb signatures.rb facts.rb scarp_project.rb].include?(f)
  old=File.readlines("../wave/main/lib/sigfactory/#{f}")[n.to_i-1]
  src=File.readlines("main/lib/sigfactory/#{f}")
  pos=src.each_index.select{src[_1]==old}.min_by{(_1+1-n.to_i).abs}
  r[1]="#{f}:#{pos+1}" if pos
  warn r.first unless pos
 end
 case r.first
 when "scope"
  r[1]="signatures.rb:4662"
  r[4]="each normal exit gives an ungrouped relation, nil or false; where receives a nonempty argument list after expansion"
  r[13]="empty positional or keyword splat returns WhereChain despite admitted reading"
  r[15,2]=["Args.positive (arity only)","pin/reflect.rb (synthetic body locations)"]
 when "Assigned","Assigned.halts"
  r[1]="assigned.rb:183" if r.first=="Assigned.halts"
  r[12,2]=["unknown","prior string fail no longer typed Integer"]
  r[16,2]=["pin/literal.rb and assigned_test.rb 19/54","probe-only"]
 when "Scarp.value"
  r[16]+="; UNKNOWN expands to raise/fail; external checker not rerun"
 when "Registry.count","Registry.size","Registry.minimum","Registry.maximum","query.registry","query.associations"
  r[4]+=" / ungrouped default and collection scopes"
  r[16]="pin/group.rb: default and association grouping, 8 reads"
  r[17]="probe-only" if r[17]=="open"
 when "query.forward","scope.extension"
  r[4]+=" / scope proof survives dependencies and grouping"
  r[16]+="; pin/reflect.rb (dependency only)"
 else next
 end
 changed<<r
end
r=rows.find{_1.first=="scope"}.dup
r[0,2]=["query.grouped","signatures.rb:4699"]
r[2]="default_scope,has_many,has_and_belongs_to_many"
r[4,7]=["default and collection checks cover all grouping paths","withhold scalar aggregate","65","unknown","13","unknown","unknown"]
r[12,2]=["unknown","finite cases only"]
r[15,7]=["-","pin/group.rb","probe-only","r342","M8.query.grouped","retract on unresolved grouping or changed receiver","-"]
rows<<r
changed<<r
raise unless rows.map(&:first).uniq.size==342 && rows.all?{_1.size==22}
{"../ledger.tsv"=>rows,"changed.tsv"=>changed}.each{|path,rs|File.open(path,"w"){|f|f.puts head;rs.each{|row|f.puts row.join("\t")}}}
p rows.group_by{_1[17]}.transform_values(&:size)
