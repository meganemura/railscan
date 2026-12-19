require_relative "concern_read"
require_relative "../../bridge133"

dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
base = File.read("#{dir}/poly_cache.rbs")
raise unless Digest::SHA256.hexdigest(base) == "6703dbcf61c6aee594c6b34cc855add75ef1757223209418ad667a78b6a7ca91"
raise unless Bridge133.sha("#{dir}/assoc.json") == "34c8bad5e4c98d82d3d82d2e88f092769450372ad3ef5c2f8b55d248bc1b3737"
raise unless Bridge133.sha("#{root}/db/schema.rb") == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
table = File.read("#{root}/db/schema.rb").split('create_table "categories",',2).last.split("\n  end",2).first
raise unless table.include?('t.string "category"')
before = decode(base)
[["Story","topic","Topic"],["Tag","category","Category"]].each do |owner,name,target|
  raise unless before.include?(["::#{owner}",name,:instance,["() -> ::#{target}?"]])
  raise unless before.include?(["::#{owner}","#{name}=",:instance,["(::#{target}?) -> ::#{target}?"]])
end
assoc = JSON.load_file("#{dir}/assoc.json")
raise unless assoc.one? { |f| f.values_at("owner","name","target","blocked") == ["Topic","headline","Story",["headline"]] }
ids = [935,936,937,998,1000,1023,1032,1035]
defs = Bridge133.inventory(root).to_h { |r| [r[:slots].last[:index], r] }.slice(*ids)
pins = JSON.load_file("#{dir}/lobsters.json").to_h { |p,s,_| [p,s] }
raise unless defs.size == ids.size
defs.each_value do |r|
  raise unless pins.fetch(r[:path]) == r[:sha] && r[:node].slice == File.binread("#{root}/#{r[:path]}").byteslice(r[:site][1]...r[:site][2]) && r[:key][1] == "instance"
end
args = {1000 => ["::String"],1035 => ["::Story","::String"]}
deps = {
  "Story#topic"=>[935,936,937,1035], "Topic#super.headline"=>[937,1023,1032],
  "selfStory"=>[937], "present"=>[935,936], "idComparison"=>[935,936],
  "Tag#category"=>[998],"Category#category"=>[998],"Category.find_by"=>[1000],"interpolate"=>[1032]
}
runs = JSON.load_file("#{dir}/assoc_chain.json")
raise unless runs.map(&:first).sort == ["",*deps.keys].sort
runs.each_with_index do |(cut,results),index|
  raise unless results.map(&:first) == ids - deps.fetch(cut,[])
  raw = +""
  expected = results.map do |i,ty|
    r = defs.fetch(i)
    owner,_,name = r[:key]
    inputs = args.fetch(i,[])
    raise unless r[:signature].map(&:first) == ["req"] * inputs.size
    sig = "(#{inputs.join(', ')}) -> #{ty}"
    raw << "class #{owner}\n  def #{name}: #{sig}\nend\n"
    [owner,name,:instance,[sig]]
  end
  file = "#{dir}/assoc_chain#{index}.rbs"
  File.write(file,base + raw)
  rows = decode(File.read(file))
  raise unless rows == before + expected && rows.map { |r| r.take(3) }.uniq.size == rows.size
end
evidence = defs.map { |i,r| [i,r[:slots].map { |s| s[:id] },r[:node].slice,deps.select { |_,affected| affected.include?(i) }.keys] }
File.write("#{dir}/assoc_chain_sources.json",JSON.generate(evidence))
p [runs.size,defs.size,defs.values.sum { |r| r[:slots].size }]
