require "json"
report,proof=ARGV.map{|p|JSON.parse(File.read(p))}
files=report["files"].to_h{|f|[f["path"],f["calls"]]}
results=proof["proof"].map do |r|
  calls=files.fetch(r["path"]).select{|c|c["start"]==r["pos"]}
  call=calls.select{|c|c["method_name"]=="to_i"}
  raise unless call.one? && call.first["kind"]=="untyped" && call.first["receiver_type"]=="untyped"
  raise unless calls.any?{|c|c["method_decls"]==["::ActionController::Parameters#[]"] && c["return_type"]=="untyped"}
  expected=r["active"] ? "::Integer" : "untyped"
  raise unless call.first["return_type"]==expected
  expected
end
p results.tally
