# Standalone Rails type, no application boot or DB.
require "active_record"
require "active_support/time"

def json_value?(v,seen={})
  case v
  when nil,true,false,Integer,Float,String then true
  when Hash,Array
    return false if seen[v.object_id]
    nested=seen.merge(v.object_id=>true)
    if Hash===v
      v.all? { |k,x| String===k && json_value?(x,nested) }
    else
      v.all? { json_value?(_1,nested) }
    end
  else false
  end
end

type=ActiveRecord::Type::Json.new
previous=ActiveSupport.parse_json_times
begin
  ActiveSupport.parse_json_times=false
  raw={k:[:token,1,2.5,true,nil]}
  assigned=type.cast(raw)
  stored=type.deserialize(type.serialize(raw))
  raise unless assigned==stored && json_value?(assigned) && assigned["k"][0]=="token"
  raw[:k] << Object.new
  raise unless json_value?(assigned)
  shared=assigned.fetch("k")
  shared << Object.new
  raise if json_value?(assigned)
  raise unless json_value?(stored)
  cyclic=[]
  cyclic << cyclic
  raise if json_value?(cyclic)
  date='{"when":"2024-03-04"}'
  raise unless json_value?(type.deserialize(date))
  ActiveSupport.parse_json_times=true
  raise if json_value?(type.deserialize(date))
  puts "cast and stored agree; detached input, nested alias, cycle and date conversion checked"
ensure
  ActiveSupport.parse_json_times=previous
end
