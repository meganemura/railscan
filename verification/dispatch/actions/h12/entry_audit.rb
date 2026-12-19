require "json"
proof,diff=ARGV.map{|path|JSON.parse(File.read(path))}
expected={}
%w[reads other].each do |group|
  proof.fetch(group).each do |r|
    k=r.values_at("path","pos")
    raise if expected.key?(k)
    expected[k]=group=="reads" ? "::String" : "::request_value"
  end
end
p expected.values.tally
diff.fetch("changes").each do |r|
  path,pos,_,name=r.fetch("site")
  next unless name=="[]"
  raise unless r["delta"]==1 && r["before"].first.last==["::ActionController::Parameters#[]"]
  type=expected.delete([path,pos])
  raise [type,r["after"]].inspect unless type && r["after"].first.take(2)==["typed",type]
end
raise unless expected.empty?
