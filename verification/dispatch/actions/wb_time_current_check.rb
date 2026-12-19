require "json"
require "digest"
def extract(path)
  doc=JSON.parse(File.read(path))
  sites={}
  doc.fetch("files").each do |file|
    (file["calls"]||[]).each do |row|
      next unless row["method_decls"]==["::Time.current"]
      key=[file.fetch("path"),row.fetch("start"),row.fetch("end"),row.fetch("method_name")]
      raise if sites.key?(key)
      sites[key]=row.values_at("kind","return_type")
    end
  end
  [doc["failed"],sites]
end
out,*pairs=ARGV
raise unless pairs.size==4
evidence=pairs.each_slice(2).map do |before,after|
  old_failed,old=extract(before)
  new_failed,now=extract(after)
  raise unless old_failed==new_failed && old.size==now.size && !now.empty?
  old.each do |key,previous|
    raise unless previous==["typed","untyped"]
    kind,ty=now.fetch(key)
    raise unless kind=="typed" && ty.delete("()").split(" | ").sort==%w[::ActiveSupport::TimeWithZone ::Time]
  end
  {failed:new_failed&.keys,sites:now.keys,inputs:[before,after].map{|p|Digest::SHA256.file(p).hexdigest}}
end
both=evidence.first[:sites]&evidence.last[:sites]
p [evidence.map{|x|x[:sites].size},both.size]
File.write(out,JSON.pretty_generate({evidence:,both:,verified:false,rename:false}))
