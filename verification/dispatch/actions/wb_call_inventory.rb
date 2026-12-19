require "json"
# Export-level inventory only. Named aliases are not expanded.
ARGV.each do |path|
  report=JSON.parse(File.read(path))
  calls=report.fetch("files").select{|f|f["kind"]=="ruby"}.flat_map{|f|f.fetch("calls")}
  buckets=calls.map do |r|
    next "no_kind" unless r["kind"]
    next r["kind"] unless r["kind"]=="typed"
    type=r["return_type"]
    next "missing_type" if type.to_s.empty?
    next "unknown_or_nonvalue" if type.match?(/\b(untyped|void|bot)\b/)
    "typed_result"
  end.tally
  puts JSON.generate(path:,total:calls.size,buckets:,failed:report["failed"]&.keys)
end
