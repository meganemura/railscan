require "json"
require "digest"
root = ARGV.fetch(0)
paths = %w[regsym guards42 hostguard].map { |stage| "#{root}/#{stage}.json" }
reports = paths.map do |path|
  files = JSON.parse(File.read(path)).fetch("files")
  calls = files.flat_map do |file|
    Array(file["calls"]).filter_map do |c|
      next unless c["kind"]
      [[file["path"], *c.values_at("start", "end", "method_name", "node")], c.values_at("kind", "return_type", "method_decls")]
    end
  end
  diag = files.flat_map { |f| Array(f["diagnostics"]).map { |d| [f["path"], d] } }
  [calls.group_by(&:first).transform_values { |cs| cs.map(&:last) }, diag]
end
(a, d), (b, e), (c, f) = reports
raise unless [a,b,c].map { |h| h.transform_values(&:size) }.uniq.one?
change = d.select { |path, row| path == "app/controllers/login_controller.rb" && row["start"]["line"] == 164 }
raise unless change.one?
args = change.first.last.fetch("call").fetch("arguments")
raise unless args == [{"node"=>"send", "type"=>"untyped"}]
args.first["type"] = "::String"
raise unless d.tally == e.tally
removed = e - f
raise unless e.tally == (f + removed).tally
expected = [["email_blocklist_validation",11,7,"email"],["email_blocklist_validation",11,36,"email"],
            ["username_attribute",25,50,"username"],["username_attribute",27,27,"username"]]
raise unless removed.size == expected.size
expected.each do |file,line,col,key|
  raise unless removed.one? { |path,r| path == "app/models/concerns/#{file}.rb" &&
    r["start"].values_at("line","column") == [line,col] && r["header"].end_with?("does not have method `#{key}`") }
end
def known(rows)
  rows.count { |kind,type,_| kind == "typed" && type && !%w[bot untyped].include?(type) }
end
rows = a.keys.filter_map do |site|
  values = [a,b,c].map { |h| h.fetch(site) }
  next if values.uniq.one?
  {site:, values:, delta: known(values.last) - known(values.first)}
end
p rows.group_by { |r| r[:site][3] }.transform_values { |rs| rs.sum { |r| r[:delta] } }
File.write("#{root}/state_audit.json", JSON.pretty_generate({pins: paths.map { |p| Digest::SHA256.file(p).hexdigest }, rows:}))
