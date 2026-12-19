require "json"
require "digest"
require "rbs"
dir=ARGV.first
def checked(dir,file,digest)
  raw=File.read("#{dir}/#{file}")
  raise file unless Digest::SHA256.hexdigest(raw)==digest
  raw
end
plan=JSON.parse(checked(dir,"owner_plan.json","bf2c97038b73f53d4c397049fd8a4d01ee10ab1098c15a36361fd60b9126dac9"))
controls=JSON.parse(checked(dir,"capture_controls.json","3de2a281f12837016e70b5e1bc4ca6a7f2440b281c5f6f1475902bc2785b5234"))
src=checked(dir,"search_bundle.rbs","e2724c039f03d7517440d1d60ff8b5625fcf235ed0a6abe53c77d05948bbe08a")
def entries(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    d.members.map do |m|
      raise unless m.kind==:instance && !m.visibility
      {owner:d.name.to_s,name:m.name.to_s,signatures:m.overloads.map{|o|o.method_type.to_s}}
    end
  end
end
rows=entries(src)
raise unless rows.map{|r|[r[:owner].delete_prefix("::"),r[:name]]}==plan.map{|p|p.first(2)}
before,after=controls.values_at("isolated","shadow").map{|r|r.fetch("status")}
cuts=plan.each_index.filter_map{|i|plan[i][1] if before[i]=="site" && after[i]!="site"}
raise unless cuts==["page"]
graphs=JSON.load_file("#{dir}/closure_inputs.json")
outputs=graphs.first(24).map.with_index do |g,i|
  absent=g.reject{|n|n["live"]}.map{|n|n["key"]}
  raise unless absent==(i==0 ? [] : [graphs.first[i-1]["key"]])
  keep=g.select{|n|n["keep"]}.map{|n|n["key"]}
  lines=src.lines
  RBS::Parser.parse_signature(src).last.each do |d|
    next unless d.name.to_s=="::Search"
    d.members.each do |m|
      next if keep.include?(m.name.to_s)
      raise unless m.location.start_line==m.location.end_line
      lines[m.location.start_line-1]=""
    end
  end
  raw=lines.join
  File.write("#{dir}/shadow_page.rbs",raw) if absent==cuts
  entries(raw)
end
File.write("#{dir}/closure_outputs.json",JSON.generate(outputs))
p outputs.map(&:length).tally
