require "active_support"
require "active_support/time"
require "json"
require "digest"
m=Time.method(:current)
file,line=m.source_location
results=[nil,"UTC","Asia/Tokyo"].map do |key|
  Time.use_zone(key){[key,Time.zone&.class&.name,Time.current.class.name]}
end
weekday=Time.use_zone("Asia/Tokyo") do
  t=Time.zone.local(2026,12,21)
  owner=t.method(:method_missing)
  [owner.owner.name,Digest::SHA256.file(owner.source_location.first).hexdigest,t.monday?,t.utc.monday?]
end
puts JSON.pretty_generate({weekday:,owner:m.owner.to_s,line:,pin:Digest::SHA256.file(file).hexdigest,results:})
