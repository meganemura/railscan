require "digest"
require "json"
sha=File.read("HEAD").strip
specs=JSON.parse(File.read("current/contracts.json"))["contracts"]
locations=File.readlines("current/contracts.json").each_with_index.filter_map { |l,i| i+1 if l.start_with?("      \"name\": ") }
baseline=File.readlines("a91293ad.tsv",chomp:true)
rules=File.readlines("../families.psv",chomp:true).map { _1.split("|") }.to_h { |id,file,needle,*| [id,[file,needle]] }
rules["Results.override"]=["signatures","library = nil if library && how"]
updates={
 "Parameters.public"=>["immediate and deferred names must retain every feasible caller","dynamic.rb:main splat/handle refused, zero-arg control kept"],
 "Parameters.dynamic"=>["method handles retain unknown argument counts, ordinary direct sends preserve arity","dynamic.rb:main splat/handle refused, zero-arg control kept"],
 "Reassigned"=>["same-type writes known, repeated writes covered, no reported diagnostics","audit.rb:8 checks incl missing and diagnostic"],
 "Results.override"=>["library answer and contract lookup complete for each effective owner","audit.rb:library hold and body control"]
}
File.open("../ledger.tsv","w") do |out|
 File.open("changed.tsv","w") do |changes|
  head=baseline.shift
  [changes,out].each { _1.puts head }
  baseline.each do |line|
    row=line.split("\t",-1)
    id=row.first
    row[14]=sha
    if id.start_with?("Contract.")
      idx=id.split(".")[1].to_i-1
      row[1]="contracts.json:#{locations.fetch(idx)}"
      if [6,7,8].include?(idx)
        spec=specs.fetch(idx)
        row[4]=row[4].split(" / ").first+" / "+spec["assumed"].join(" / ")
        if idx>6
          row[4]+=" / exact helper identity even inside previously reviewed modules"
          row[13]="merged.rb:Instrumentation helper"
          row[16]="class override withdrawn, module override not withdrawn"
          row[15]+=";Effects.ownerAlone,checkedLookup"
        end
        changes.puts row.join("\t")
      end
    end
    if rules.key?(id)
      file,needle=rules.fetch(id)
      line_no=File.readlines("current/#{file}.rb").index { _1.include?(needle) }
      raise id unless line_no
      row[1]="#{file}.rb:#{line_no+1}"
    end
    if updates.key?(id)
      row[4],row[16]=updates.fetch(id)
      row[12]="unknown"
      row[13]="not established"
      row[17]="probe-only"
      changes.puts row.join("\t")
    end
    out.puts row.join("\t")
  end
 end
end
rows=File.readlines("../ledger.tsv",chomp:true).drop(1).map { _1.split("\t",-1) }
additional=[
 ["Plain.objectMixin","signatures.rb","under_object =","include,prepend","module self remains valid under Object ancestry and no unknown host","BasicObject","ancestor cycle and retained includes"],
 ["Plain.externalRBS","project.rb","def external_signatures","@unknown","external signatures truthful and matched by target, group, file and digest","external declaration","changed and removed constant"],
 ["Plain.cache","workspace.rb","checked + project.dependency_signatures","@unknown","signature content or path change invalidates cached decisions","recomputed result","same directory and changed file"]
]
File.open("../ledger.tsv","a") do |out|
 File.open("changed.tsv","a") do |changes|
  additional.each_with_index do |(name,file,anchor,sel,pre,type,probe),i|
    loc=File.readlines("current/#{file}").index { _1.include?(anchor) }+1
    counts=sel=="@unknown" ? ["NA"]*5 : rows.find { _1[2]==sel }.slice(6,5)
    row=[name,"#{file}:#{loc}",sel,"dispatch",pre,type,*counts,"no","unknown","not established",sha,"-",probe,"probe-only","r#{rows.size+i+1}","M8."+name,"withdraw on source, ancestry or external signature change","-"]
    [out,changes].each { _1.puts row.join("\t") }
  end
 end
end
File.open("Rows.lean","w") do |f|
 f.puts "import Audit","namespace Audit.Current"
 File.readlines("../ledger.tsv",chomp:true).drop(1).each do |l|
   r=l.split("\t",-1)
   raise r.first unless r.size==22
   f.puts "-- #{r[0]}: #{r[4]}","def #{r[18]} (facts : Facts) : Prop := Premise facts .#{r[3]}"
 end
 f.puts "end Audit.Current"
end
