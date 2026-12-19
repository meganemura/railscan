require "json"
report,proof=ARGV.map{|path|JSON.parse(File.read(path))}
files=report["files"].to_h{|f|[f["path"],f["calls"]]}
counts=Hash.new(0)
proof.fetch("proof").each do |r|
  calls=files.fetch(r["path"]).select{|c|c["start"]==r["pos"] && c["method_name"]=="[]"}.sort_by{|c|c["end"]["column"]}
  raise unless calls.size==2
  inner,outer=calls
  if r["parent_active"]
    raise unless inner["return_type"].include?("::ActionController::Parameters") && r["witness"]
    counts[:parent]+=1
  else
    raise unless inner["return_type"]=="untyped"
  end
  if r["active"]
    raise unless outer["return_type"]=="::request_value"
    counts[outer["kind"]]+=1
  end
end
p counts
