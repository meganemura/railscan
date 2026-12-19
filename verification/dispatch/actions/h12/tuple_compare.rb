require "json"
base,trial=ARGV.map{|p|JSON.parse(File.read(p)).fetch("files")}
diagnostics=->(fs){fs.flat_map{|f|Array(f["diagnostics"]).map{|d|[f["path"],d]}}}
a,b=[base,trial].map(&diagnostics)
removed=a.select{|p,d|p=="app/models/hotspot_term.rb" && d["start"]=={"line"=>27,"column"=>24} && d["header"]=="Type `(::Float | nil)` does not have method `-`"}
raise unless removed.one? && (a-removed).tally==b.tally
calls=->(fs){fs.flat_map{|f|Array(f["calls"]).select{|r|r["kind"]}.map{|c|[f["path"],c["start"],c["end"],c["method_name"],c["node"]]}}}
raise unless calls.call(base).tally==calls.call(trial).tally
values=trial.flat_map{|f|Array(f["calls"])}.select{|c|c["method_decls"]==["::ActiveModel::Validations::ClassMethods#validates"]}
raise unless values.size==120 && values.all?{|c|c["return_type"].start_with?("::Hash[::Symbol,") && !c["return_type"].include?("untyped")}
p [a.size,b.size,values.size]
