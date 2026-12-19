require_relative "core_trace"
def retry_code(duplicate)
  10.times do
    return unless duplicate
  end
  raise "too many hash collisions"
end
a=probe(Integer,:times){retry_code(false)}
b=probe(Time,:initialize,[2012,7,3]){Time.new(2012,7,3)}
p a,b
raise unless a.last(4)==["NilClass","NilClass",false,false]
raise unless b.last(2)==[false,true]
