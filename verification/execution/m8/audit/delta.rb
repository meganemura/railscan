require "json"
sha=File.read("HEAD").strip
base=File.readlines("d7084628.tsv",chomp:true)
header=base.shift
dir="main/lib/sigfactory"
specs=JSON.parse(File.read("#{dir}/contracts.json"))["contracts"]
raw=File.readlines("#{dir}/contracts.json")
locs=raw.each_index.select { |i| raw[i].start_with?('      "name": ') }
anchors=File.readlines("../families.psv",chomp:true).to_h { |s| a=s.split("|");[a[0],a[2]] }
anchors.merge!("Results.override"=>"library = nil if library","Assigned.halts"=>"@verdict.ends?", "Guards.halts"=>"def stops?", "Plain.cache"=>"checked + project.dependency_signatures","Plain.externalRBS"=>"def external_signatures","Plain.objectMixin"=>"under_object =")
changed=[]
rows=base.map do |l|
 r=l.split("\t",-1)
 id=r.first
 file=r[1].split(":").first
 r[14]=sha
 if id.start_with?("Contract.")
   idx=id.split(".")[1].to_i-1
   raise id unless id.split(".",3).last==specs[idx]["name"]
   r[1]="contracts.json:#{locs.fetch(idx)+1}"
 elsif (anchor=anchors[id])
   pos=File.readlines("#{dir}/#{file}").index { |line| line.include?(anchor) }
   raise id unless pos
   r[1]="#{file}:#{pos+1}"
 elsif file=="signatures.rb"
   old=File.readlines("../next/current/signatures.rb")
   line=r[1].split(":").last.to_i-1
   places=File.readlines("#{dir}/signatures.rb").each_with_index.filter_map { |str,i| i if str==old[line] }
   raise id if places.empty?
   r[1]="signatures.rb:#{places.min_by { |i| (i-line).abs }+1}"
 end
 probe=nil
 witness=nil
 case id
 when /record_persistence: .*#(save!?|update!?|toggle!)$/
   r[5]=specs[idx]["typed"].first["type"]
   probe="persistence.rb: absorbed rollback now covered"
 when "Registry.update","Registry.update!","Registry.toggle!"
   r[5]=r[5].sub(%r{/(bool|true) },'/\1_or_nil ')
   probe="persistence.rb: nil in bound"
 when "enum.bang"
   r[4]="include absorbed rollback and true on successful update"
   r[5]="true?"
   probe="persistence.rb: rollback nil"
 when /controller_results: .*#redirect_(to|back_or_to)$/
   probe="h6.rb: same module different selector revoked"
 when "Assigned","Assigned.halts","Results.ivar","Guarded","Guards","Guards.halts","ViewVariables","FormatArms"
   r[4]+=" / all literal and generated halt names recognized"
   r[15]=[r[15],"Initial.mustNotReturn"].reject { _1=="-" }.join(",")
   probe="ordinary def recognized"
   witness=case id
   when "Guarded","ViewVariables" then "state_string.rb:string method"
   when "Guards","Guards.halts" then "selectors.rb:string render"
   when "FormatArms" then "formats_string.rb:string fail"
   else "literal.rb:actual CLI StringNode fail" end
 when "Results.reader"
   r[4]+=" / construction must run initializer before observations"
   r[15]="Initial.exactBound"
   probe="direct allocation"
   witness="boundary.rb:raw allocation"
 when "test.self"
   probe="selectors.rb: six lexical and receiver cases"
 end
 if probe
   r[12]=witness ? "yes" : "unknown"
   r[13]=witness||"prior witness withdrawn"
   r[16]=probe
   r[17]=witness ? "counterexample" : "probe-only"
   changed<<r
 end
 r
end
extra=["Scarp.literalExit","scarp_project.rb:258","@def","exit","SIGFACTORY_LITERAL_EXIT=1, unique def, accurate node and unknown flags, normal completion only","terminal literal",*rows.find { _1.first=="Results.last" }[6..10],"no","unknown","not established",sha,"-","literal_exit.rb:5 positive,16 negative","probe-only","r#{rows.size+1}","M8.Scarp.literalExit","withdraw on changed source or analysis flags","-"]
changed<<extra
rows<<extra
raise unless rows.all? { _1.size==22 } && rows.map(&:first).uniq.size==rows.size
{"../ledger.tsv"=>rows,"changed.tsv"=>changed}.each do |path,subset|
 File.open(path,"w") { |f| f.puts header;subset.each { f.puts _1.join("\t") } }
end
File.open("Rows.lean","w") do |f|
 f.puts "import Audit","namespace Audit.Latest"
 rows.each { |r| f.puts "-- #{r[0]}: #{r[4]}","def #{r[18]} (facts : Facts) : Prop := Premise facts .#{r[3]}" }
 f.puts "end Audit.Latest"
end
p rows.group_by { _1[17] }.transform_values(&:size)
