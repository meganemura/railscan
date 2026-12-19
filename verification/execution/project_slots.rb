require_relative "slots"
require "rbs"

rows,table,sha,output = ARGV
raise unless Digest::SHA256.file(table).hexdigest == sha
data = File.readlines(table,chomp:true)
header = data.shift.split("\t")
raise header.inspect unless header.first(5)==%w[owner singleton name slot type]
slots = data.each_with_index.map do |l,i|
  cols = l.split("\t",-1)
  raise unless cols.size == header.size
  entry = header.zip(cols).to_h
  entry["singleton"] = {"true"=>true,"false"=>false}.fetch(entry["singleton"])
  entry.merge("tsv_line"=>i+2,"file"=>entry["place"].to_s,"line"=>0)
end
raise unless slots.size == 943 && slots.count { |r| r["slot"] == "return" } == 613
definitions = JSON.parse(File.read(rows))
Slots.witnesses(definitions)
items = Slots.join(definitions,slots)
raise unless items.size == slots.size
direct = []
items.each do |item|
  sig = item[:signature]
  item[:hold] << "numeric_review" if sig["type"].include?("BigDecimal")
  next unless item[:hold].empty? && sig["slot"] == "return"
  ty = sig["type"]
  RBS::Parser.parse_type(ty,require_eof:true)
  ir = item.fetch(:ir)
  body = ir.fetch("node")
  next unless body["op"] == "seq" && body["xs"].one?
  tail = body["xs"].first["node"]
  next unless tail["op"] == "call"
  key = tail["arg"]
  hash,from,to,method,index = key.split(":")
  d = item.fetch(:definition)
  raise unless hash == d["sha"] && d["start"] <= Integer(from) && Integer(to) <= d["stop"] && index
  direct << {line:sig["tsv_line"],ir:ir,ty:ty,key:key,method:method}
end
FileUtils.mkdir_p(output)
File.write("#{output}/items.json",JSON.generate(items))
File.write("#{output}/term.json",JSON.generate(direct))
kept = items.select { |r| r[:hold].empty? }
File.write("#{output}/writes.json",JSON.generate(kept.filter_map { |r| s=r[:signature]; {line:s["tsv_line"],expr:r[:ir],ty:s["type"]} if s["slot"]=="return" }))
puts JSON.generate(total:items.size,lower:items.count { _1[:lower] },holds:items.flat_map { _1[:hold] }.tally,
  candidates:kept.size,returns:kept.count { _1[:signature]["slot"] == "return" },
  witnesses:kept.count { _1[:synthetic] && _1[:signature]["slot"] == "return" },direct:direct.size)
