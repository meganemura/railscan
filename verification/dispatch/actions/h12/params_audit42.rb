require "json"
baseline, trial = ARGV
left, right = [baseline,trial].map do |path|
  files = JSON.parse(File.read(path))["files"]
  calls = files.flat_map { |f| Array(f["calls"]).filter_map { |c| [f["path"], c["start"], c["end"], c["method_name"], c["node"]] if c["kind"] } }
  diag = files.flat_map { |f| Array(f["diagnostics"]).map { |d| [f["path"],d] } }
  [calls,diag]
end
raise unless left.first.tally == right.first.tally
diff = left.last - right.last
raise unless diff.one?
path, d = diff.first
raise unless path == "app/controllers/mod/mails_controller.rb" && d["start"] == {"line"=>31,"column"=>17}
args = d.fetch("call").fetch("arguments")
raise unless args == [{"node"=>"send","type"=>"untyped"}]
args.first["type"] = "(::ActionController::Parameters & ::_AllowedParameters)"
raise unless left.last.tally == right.last.tally
p [right.first.size,right.last.size]
