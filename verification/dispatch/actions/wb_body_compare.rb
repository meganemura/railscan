require "json"
require "digest"
out,*paths=ARGV
raise unless paths.size==8
rows=paths.each_slice(2).map do |report,delta|
  files=JSON.parse(File.read(report)).fetch("files").to_h{|f|[f.fetch("path"),f]}
  d=JSON.parse(File.read(delta))
  raise unless %w[missing added held drift errors_added].all?{|key|d.fetch(key).empty?}
  raise unless d.fetch("errors_removed").all?{|(_,diag),_|diag["code"]=="Ruby::FallbackAny"}
  d.fetch("gains").map do |key|
    path,a,b,name=key
    hits=files.fetch(path).fetch("calls").select{|r|r.values_at("start","end","method_name")==[a,b,name]}
    raise unless hits.one?
    kind,decls,type=hits.first.values_at("kind","method_decls","return_type")
    raise unless kind=="typed" && !decls.to_a.empty? && !type.include?("untyped")
    [key,decls,type]
  end.sort_by(&:to_s)
end
a,b,one,two=rows
raise unless rows.map(&:size)==[14,14,12,2] && a==b && (one+two).sort_by(&:to_s)==a
File.write(out,JSON.generate({inputs:paths.map{|p|Digest::SHA256.file(p).hexdigest},calls:a,verified:false,rename:false}))
puts "14 conditional gains, partition 12+2"
