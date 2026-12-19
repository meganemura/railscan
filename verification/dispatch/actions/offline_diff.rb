require "json"
ARGV.each do |out|
  before,after = %w[before after].map do |tag|
    files = JSON.parse(File.read("#{out}/#{tag}.json")).fetch("files")
    sources = files.select { _1["kind"] == "ruby" }
    raise unless sources.any? && sources.all? { _1["status"] == "typed" }
    diagnostics = files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["header"]] } }
    calls = sources.flat_map do |f|
      f["calls"].map do |c|
        [[f["path"],c["start"],c["end"],c["method_name"]],c.slice("kind","method_decls","return_type")]
      end
    end
    raise unless calls.to_h.size == calls.size
    [diagnostics,calls.to_h]
  end
  old,prev = before
  now,cur = after
  gained = cur.keys.select { |k| prev.dig(k,"return_type") == "untyped" && ![nil,"untyped"].include?(cur.dig(k,"return_type")) }
  lost = prev.keys.select { |k| prev.dig(k,"kind") == "typed" && prev.dig(k,"method_decls") != cur.dig(k,"method_decls") }
  if out.end_with?("-checked")
    raise unless old.tally == now.tally && lost.empty? && prev.keys.sort_by(&:to_s) == cur.keys.sort_by(&:to_s)
    raise if prev.any? { |k,c| (c["kind"] == "typed" && cur[k]["kind"] != "typed") || (c["return_type"] != "untyped" && cur[k]["return_type"] != c["return_type"]) }
  end
  p [out,old.size,now.size,(now-old).size,(old-now).size,prev.size,cur.size,gained.size,lost.size]
  p (now-old).take(3)
  File.write("#{out}/changes.json",JSON.pretty_generate({added:now-old,removed:old-now,gained:,lost:}))
end
