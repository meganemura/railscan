require "json"
report,out=ARGV
rows=[]
JSON.parse(File.read(report))["files"].each do |file|
  file["calls"].to_a.each do |c|
    next unless c["method_name"]=="send" && c["receiver"] && c.dig("receiver","node")!="self"
    next unless c["arguments"]&.map{|a|a["node"]}==["lvar"] && c["keywords"]=={} && c["keyword_splats"]==[]
    known=c["kind"]=="typed" && c["method_decls"]==["::Kernel#send"]
    rows<<{site:[file["path"],c["start"],c["end"]],owner:known,receiver:c["receiver_type"],
      missing:(known ? [] : ["owner"])+%w[exact_heads stable_interval lexical_lookup],
      exclude_entry:false,rename:false}
  end
end
raise unless rows.size==4 && rows.count{|r|r[:owner]}==2
File.write(out,JSON.generate(rows))
puts "known 2/4, closed 0/4"
