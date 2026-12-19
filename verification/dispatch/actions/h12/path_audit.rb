require "json"
proof,diff=ARGV.map{|p|JSON.parse(File.read(p))}
expected=proof["reads"].map do |r|
  raise unless r["entries"].any? && r["entries"].all?{|entry|entry.last.include?(r["key"])}
  [r["path"],r["pos"]]
end
actual=diff["changes"].filter_map do |r|
  path,pos,_,name=r["site"]
  next unless name=="[]"
  raise unless r["before"].first.last==["::_RequestFields#[]"] &&
    r["after"].first.take(2)==["typed","::String"] && r["delta"]==1
  [path,pos]
end
raise unless actual.tally==expected.tally
puts actual.size
