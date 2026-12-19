# Observe arguments separately from normal returns.
def run(values)
  read=-> { values.shift }
  seen=[]
  format=->(v) { seen << v.class; "#{v[0..3]}-#{v[4..7]}" }
  value=format.call(read.call) if read.call
  [seen,value]
rescue NoMethodError => e
  raise unless e.name==:[] && e.receiver.nil?
  [seen,:raised]
end
raise unless run([nil,"abcd"])==[[],nil]
raise unless run(["abcd","abcd"])==[[String],"abcd-"]
raise unless run(["abcd",nil])==[[NilClass],:raised]
raise unless run(["abcd",["x"]])==[[Array],"[\"x\"]-"]
puts "skip, normal, exceptional re-read, open writer OK"
