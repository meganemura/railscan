require File.expand_path("verification/derive/inventory")
# Compare independently derived normal exits using the application's own
# byte offsets. Never count an identical slot twice across producers.
root,pos,constructors,channel,public_dir,direct_dir,dest = ARGV
inputs = File.readlines(pos).map { JSON.parse(_1) }
public_rows,direct_rows = [public_dir,direct_dir].map { Inventory.measure(root,_1) }
raise unless inputs.size == 81 && inputs.sum { _1.last.length } == 55
proof = JSON.parse(File.read(constructors))
ch = JSON.parse(File.read(channel))
proof << { "key"=>ch.fetch("key"),"path"=>direct_rows.find { _1[:key].map(&:to_s) == ch.fetch("key") }.fetch(:path),
           "sha"=>ch["dependencies"].first.fetch("sha"),"byte"=>ch.fetch("name_byte"),"type"=>"::"+ch.fetch("result") }
raise unless proof.size == 10 && proof.map { _1["key"] }.uniq.length == 10
mapped = proof.map do |e|
  index = direct_rows.each_index.select do |i|
    row = direct_rows.fetch(i)
    row[:key].map(&:to_s) == e["key"] && row[:sha] == e["sha"] && row[:path] == e["path"] &&
      row[:node].name_loc.start_offset == e["byte"]
  end
  raise e.inspect unless index.one?
  a,b = public_rows.fetch(index.first),direct_rows.fetch(index.first)
  raise unless a[:key] == b[:key] && b[:types].last == e["type"]
  raise unless a[:types].last == (e["key"].last == "initialize" ? "void" : e["type"])
  raise unless inputs.one? { |path,sha,key,loc,_| [path,sha,loc[1]] == e.values_at("path","sha","byte") && key.last == e["key"].last }
  {id:[e["path"],e["sha"],e["byte"],nil],direct:e["type"],public:a[:types].last,verified:false}
end
File.write(dest,JSON.pretty_generate(mapped))
p mapped.size
