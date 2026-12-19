require "active_support"
require "active_support/cache"
require "bigdecimal"
cache=ActiveSupport::Cache::MemoryStore.new
key="aggregate"
calls=0
2.times do
  data=cache.fetch(key){calls+=1;{stddev:nil,avg:BigDecimal("1.25")}}
  raise unless data[:stddev].to_f==0.0 && data[:avg].to_f==1.25
end
raise unless calls==1
cache.write(key,{"avg"=>42})
data=cache.fetch(key){raise "unexpected miss"}
raise unless data[:avg].to_f==0.0 && !data.key?(:avg)
cache.write(key,:stale)
raise unless cache.fetch(key){raise "unexpected miss"}==:stale
puts "clean hit/miss and stale schema cases OK"
