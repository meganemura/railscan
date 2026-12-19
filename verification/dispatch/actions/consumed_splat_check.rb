require "json"
dir=ARGV.fetch(0)
valid=[3,4,7,9,11,12,13,15,17,19,22]
invalid=[5,6,8,10,14,16,18,20,21]
%w[scarp steep].product(%w[before after]).each do |engine,phase|
  doc=JSON.parse(File.read("#{dir}/#{engine}-#{phase}.json"))
  file=doc.fetch("files").find{|f|f.fetch("path")=="sample.rb"}
  rows=file.fetch("calls")
  raise unless rows.map{|r|r["start"]["line"]}.sort==(valid+invalid).sort
  rows.each do |row|
    line=row.fetch("start").fetch("line")
    success=phase=="after" ? valid.include?(line) : line==7
    raise [engine,phase,line].inspect unless row["kind"]==(success ? "typed" : "error")
    next unless success
    expected=line==12 ? "::Integer" : "::String"
    raise [engine,phase,line,row["return_type"]].inspect unless row["return_type"]==expected
  end
  puts "#{engine} #{phase}: #{rows.count{|r|r["kind"]=="typed"}}/11 positives, 9/9 negatives rejected"
end
