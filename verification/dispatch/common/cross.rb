require File.expand_path("verification/derive/inventory")
root,pos,report,sig,dest = ARGV
slots = File.readlines(pos).map { JSON.parse(_1) }
rows = Inventory.measure(root,sig)
index = {}
rows.each do |r|
  name = r[:node].name_loc.start_offset
  slot = [r[:path],r[:sha],name,nil]
  raise unless slots.one? { |f,h,k,p,params| [f,h,p[1],nil] == slot && k.last == r[:key].last.to_s && params.size == r[:params].size }
  index[r[:key]] = [slot,r]
end
raise unless index.size == 81 && slots.size == 81
matches = JSON.parse(File.read(report)).fetch("rows").map do |row|
  key = [row["owner"],row["singleton"] ? :singleton : :instance,row["name"].to_sym]
  slot,r = index[key]
  prior = row["candidate"] || row["type"]
  edge = row["dependencies"]&.first
  if r && prior
    raise key.inspect unless edge && [edge["file"],edge["sha"],edge["span"]] == [r[:path],r[:sha],r[:site].drop(1)]
  end
  type = r && r[:types].last
  current = type if type && Inventory.concrete?(type)
  {key:,slot:,prior:,current:,tail_gap:!prior && row["reason"].to_s.start_with?("the value its"),
   state: !slot ? :outside : prior && current ? :overlap : prior ? :only_old : current ? :gained : :missing}
end
p matches.select { _1[:prior] }.map { _1[:state] }.tally
p matches.select { _1[:tail_gap] }.map { _1[:state] }.tally
matches.select { _1[:tail_gap] || (_1[:prior] && !_1[:current]) }.each { |r| p r.values_at(:key,:current) }
File.write(dest,JSON.pretty_generate(matches))
