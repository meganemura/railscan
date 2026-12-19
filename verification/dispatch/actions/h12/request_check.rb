require "json"
proof,diff=ARGV.map{|p|JSON.parse(File.read(p))}
expected=proof["data"]["rows"].filter_map do |path,_,pos,expr,direct|
  [path,pos] if direct && proof["keys"].any?{|k|expr=="params[#{k}]"}
end
observed=diff["changes"].filter_map do |r|
  path,pos,_,name=r["site"]
  next unless name=="[]"
  raise unless r["delta"]==1 && r["before"].first.last==["::ActionController::Parameters#[]"]
  [path,pos]
end
raise [expected.size,observed.size].inspect unless expected.tally==observed.tally
p observed.size
