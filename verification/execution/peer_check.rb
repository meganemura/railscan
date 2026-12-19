require "json"
rows = JSON.parse(File.read(ARGV.fetch(0)))
peer = JSON.parse(File.read(ARGV.fetch(1)))
raise unless peer.map { _1["line"] } == [99,259,698,725,805,1222,1255,1278]
peer.each do |entry|
  c = entry.fetch("cert")
  (owner,side,name),file,sha,(line,start,stop),index = JSON.parse(c.fetch("id"))
  found = rows.select { |r| r.values_at("file","sha","line","start","stop","name") == [file,sha,line,start,stop,name] }
  raise unless index.zero? && found.one? && found.first["ir"] == c.fetch("ir")
  r = found.first
  raise unless side == "instance" && !r["singleton"] && "::"+r["owner"] == owner
  if c["key"] && !c["key"].empty?
    raise unless r["sites"] == [c["key"]] && c["key"].split(":")[-2] == c["premise"]
    puts [entry["line"],c["premise"],entry["ty"],"requires API evidence"].join("\t")
  else
    raise unless r["sites"].empty?
    puts [entry["line"],"literal",entry["ty"]].join("\t")
  end
end
writes = JSON.parse(File.read(ARGV.fetch(2)))
raise unless writes.map { _1["line"] }.sort == [20,352,354,479,577,844,849,877,927]
writes.each do |w|
  matches = rows.select { |r| r.values_at("file","sha") == w.values_at("file","sha") && r.values_at("start","stop") == w["span"] }
  raise unless matches.one? && matches.first["ir"] == w["expr"]
end
cache = JSON.parse(File.read(ARGV.fetch(3)))
raise unless cache["line"] == 586
keys = %w[file sha start stop owner singleton name params ir sites]
raise unless rows.one? { |r| r.values_at(*keys) == cache.fetch("row").values_at(*keys) }
puts "18 matching bodies"
branches = JSON.parse(File.read(ARGV.fetch(4)))
raise unless branches.size == 4
branches.each do |b|
  raise unless rows.one? { |r| r.values_at(*keys) == b.values_at(*keys) }
end
puts "4 matching branches"
