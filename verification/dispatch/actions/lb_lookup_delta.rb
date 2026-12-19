require "json"
root=ARGV.fetch(0)
sets=%w[baseline api projection].map do |phase|
  doc=JSON.parse(File.read("#{root}/#{phase}.json"))
  source=doc.fetch("files").select{|f|f["kind"]=="ruby"}
  raise unless source.one? && source.first["status"]=="typed" && source.first["unchecked"].empty?
  row=source.first
  call=row.fetch("calls").select{|c|[1184,1237,1238,1313].include?(c.dig("start","line"))}
  p [phase,row["diagnostics"].size,call.map{|c|[c["method_name"],c["return_type"]]}]
  row["diagnostics"].map{|e|e.values_at("code","start","end","header")}
end
sets.each_cons(2){|a,b|p [(b-a).size,(a-b).size,(b-a).take(2)]}
