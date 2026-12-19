require "json"
require "digest"
root = ARGV.fetch(0)
paths = %w[allowed43 data46].map { |stage| "#{root}/#{stage}.json" }
(a,x),(b,y) = paths.map do |path|
  files = JSON.parse(File.read(path)).fetch("files")
  calls = files.flat_map do |file|
    Array(file["calls"]).filter_map do |call|
      next unless call["kind"]
      [[file["path"],*call.values_at("start","end","method_name","node")],call.values_at("kind","return_type","method_decls")]
    end
  end
  diag = files.flat_map { |f| Array(f["diagnostics"]).map { |d| [f["path"],d] } }
  [calls.group_by(&:first).transform_values { |v| v.map(&:last) }, diag]
end
raise unless a.transform_values(&:size) == b.transform_values(&:size)
diff = x-y
raise unless diff.one? && (y+diff).tally == x.tally
file,row = diff.first
raise unless file == "app/models/comment.rb" && row["code"] == "Ruby::UnannotatedEmptyCollection" &&
             row["start"].values_at("line","column") == [200,62]
changes = a.filter_map do |site, before|
  after = b.fetch(site)
  next if before.tally == after.tally
  raise site.inspect unless site.first == file && (193..200).cover?(site[1]["line"])
  {site:, before:, after:}
end
p changes.map { |c| c[:site][3] }.tally
File.write("#{root}/audit46.json",JSON.pretty_generate({pins: paths.map { |p| Digest::SHA256.file(p).hexdigest }, changes:}))
