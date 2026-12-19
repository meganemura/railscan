require "json"
rows,table = ARGV
index = JSON.parse(File.read(rows)).group_by { |r| r.values_at("file","sha","start","stop").join(":") }
def ops(t)
  node = t.fetch("node")
  [node.fetch("op")] + node.fetch("xs").flat_map { |x| ops(x) }
end
lines = File.readlines(table).map { |l| l.chomp.split("\t",-1) }.select { |a| a.first == "s4" }
raise unless lines.size == 359
lines.each do |a|
  hits = index.fetch(a[9,4].join(":"))
  raise unless hits.one?
  ir = hits.first.fetch("ir")
  root = ir.fetch("node")
  tail = root["xs"].last&.fetch("node") if root["op"] == "seq"
  kind = if a[6] != "return" then "argument"
    elsif ops(ir).include?("return") then "early"
    elsif !tail then "empty"
    elsif tail["op"] == "call" then root["xs"].one? ? "direct" : "prefix"
    else tail["op"]
    end
  puts [a[1],kind,a[7],tail && tail["op"] == "call" ? tail["arg"] : "-"].join("\t")
end
