require "json"
entries=JSON.parse(File.read("observations.json"))
lines=File.readlines("ledger.tsv",chomp:true)
header=lines.shift
lookup={
 "FormatArms"=>"safeBound,safeMiss",
 "ViewVariables"=>"viewWrite","ChangedReads"=>"keepRead,aliasLoss","Guarded"=>"mustWrite","Overloads.nilBlock"=>"blockPass",
 "Results.tail"=>"bodyExit","Results.return"=>"bodyExit",
 "Results.union"=>"bodyExit","Assigned"=>"mustWrite","Assigned.halts"=>"mustWrite",
 "Overloads.emptyKw"=>"keywordCover","Overloads"=>"oldMiss",
 "scope"=>"wrongScope","enum.bang"=>"saveBound","Registry.update!"=>"saveBound"
}
File.open("ledger.tsv","w") do |f|
  f.puts header+"\tmodel_lemma\tprobe\tstatus\tobligation\tassumption_id\twithdraw"
  lines.each_with_index do |line,i|
    row=line.split("\t",-1)
    id=row[0]
    witness=case id
    when "FormatArms" then "exits.rb:safe-write,fail (SIGFACTORY_RESPOND_TO=1)"
    when "Guarded" then "state.rb:fail-override"
    when "ViewVariables" then "state.rb:implicit"
    when "ChangedReads" then "state.rb:alias"
    when "Assigned","Assigned.halts","Results.ivar" then "flow.rb:fail-override"
    when "Guards","Guards.halts" then "flow.rb:render-override"
    when "scope" then "ar.rb:scalar"
    when "Parameters.dynamic","Parameters.public" then "dynamic.rb:main-only-D0"
    when "Overloads.nilBlock" then "overload.rb:nil-block"
    when "Overloads.emptyKw","Overloads" then "overload.rb:empty-kwargs"
    when "Registry.update!","Registry.update","Registry.toggle!","enum.bang",%r{record_persistence:.*#(update!?|toggle!|save!?)$} then "ar.rb:rollback"
    when "Registry.minimum","Registry.maximum","Registry.count","Registry.size" then "ar.rb:grouped"
    when /controller_results: .*#redirect_(to|back_or_to)$/ then "extra.rb:helper-override"
    when /controller_renders:/ then "gates.rb:render-override"
    end
    if witness
      row[12]="yes";row[13]=witness
    end
    lemma=lookup.fetch(id,"-")
    if id.start_with?("Contract.")
      group=id.split(".",3).last.split(":").first.gsub("/","__")
      files=Dir.glob("models/verification__contracts__gems__#{group}__*.lean")
      names=files.flat_map { |path| File.read(path).scan(/^theorem (\S+)/).flatten }
      lemma="family:"+names.join(",") unless names.empty?
      lemma=[lemma=="-" ? nil : lemma,"active body:changed,displaced"].compact.join(";")
      spec=JSON.parse(File.read("src/contracts.json"))["contracts"].fetch(id.split(".")[1].to_i-1)
      row[4]+=" / "+spec["assumed"].join(" / ").gsub(/[\t\n]/," ") unless spec["assumed"].empty? || row[4].include?(" / ")
    end
    probe=entries[id] || case id
    when "Results.last" then "exits.rb:local write predicate"
    when "Scarp.value" then "exits.rb:4 flag pairs"
    when "Steep.value" then "exits.rb:synthetic untyped branch"
    when "class_methods.union" then "state.rb:two hosts and patch"
    when "Receivers","Replaced","Results.forward","Parameters.initialize" then "runtime.rb:selector control"
    when "Parameters.private" then "extra.rb:keyword record and alias"
    when "Parameters.bind" then "17 accepted bindings"
    when "Reassigned" then "nil capture refused"
    when "Results.tail","Results.return","Results.union" then "String + nil"
    when "Results.delegate","Results.reader" then "state.rb:nullable pair"
    when "polymorphic.constructor" then "table exclusion"
    else "-"
    end
    status=witness ? "counterexample" : probe=="-" ? "open" : "probe-only"
    f.puts [*row,lemma,probe,status,"r#{i+1}","M8."+id,"invalidate dependent slot and recompute on premise, source or dispatch change"].join("\t")
  end
end
File.open("Rows.lean","w") do |f|
  f.puts "import Audit","namespace Audit.Rows"
  lines.each_with_index do |line,i|
    id,_,_,domain,pre=line.split("\t")
    f.puts "-- #{id}: #{pre}"
    f.puts "def r#{i+1} (f : Facts) : Prop := Premise f .#{domain}"
  end
  f.puts "end Audit.Rows"
end
