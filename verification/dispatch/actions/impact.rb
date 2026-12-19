require_relative "selection"
root,out = ARGV
rows = JSON.parse(File.read("#{out}/report.json")).fetch("rows")
counts = rows.map { _1.values_at("owner","name") }.tally
nodes = {}
calls = {}
eligible = []
rows.each do |r|
  key = r.values_at("owner","name")
  next unless r["instance"] && counts[key] == 1
  src = File.binread(File.join(root,r["path"]))
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  n = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next if n.parameters&.breadth_first_search { Prism::ReturnNode === _1 }
  nodes[key] = n
  calls[key] = []
  n.breadth_first_search do |x|
    calls[key] << x.name if Prism::CallNode === x && !x.receiver
    false
  end
  eligible << key unless r["unsupported"]
end

def solve(nodes,off,seed={})
  result = seed.dup
  loop do
    prev = result.size
    helpers = Hash.new { |h,k| h[k] = {} }
    result.each do |(owner,name),type|
      helpers[owner][name.to_sym] = {id:"helper/#{owner}##{name}",types:type.split(" | ")}
    end
    nodes.each do |key,node|
      next if result.key?(key)
      t = Selection.new(off:off,helpers:helpers[key.first]).result(node)[:type]
      result[key] = t if t
    end
    break if result.size == prev
  end
  result
end

def render(map,eligible)
  eligible.filter_map do |k|
    next unless (t = map[k])
    decl = "def #{k.last}: () ?{ (?) -> untyped } -> (#{t})"
    RBS::Parser.parse_signature("class Example\n  #{decl}\nend")
    [k,decl]
  end
end

on = solve(nodes,[])
base = render(on,eligible)
apis = [:redirect_to,:render,:respond_to,:head]
controls = (1..apis.size).flat_map { apis.combination(_1).to_a }.to_h do |off|
  api = off.join("+")
  labels = off.include?(:redirect_to) ? off + Exits::BACK : off
  dirty = calls.keys.select { (calls[_1] & labels).any? }
  loop do
    more = calls.keys.select { |k| calls[k].any? { |m| dirty.include?([k.first,m.to_s]) } } - dirty
    break if more.empty?
    dirty.concat(more)
  end
  inc = solve(nodes.slice(*dirty),off,on.except(*dirty))
  full = solve(nodes,off)
  raise unless inc == full && render(inc,eligible) == render(full,eligible)
  affected = dirty & eligible & on.keys
  lost = affected - inc.keys
  kept = affected.select { on[_1] == inc[_1] }
  p [api,rows.size,eligible.size,base.size,affected.size,lost.size,kept.size,render(full,eligible).size]
  [api,{dirty:,lost:,kept:,changed:affected-lost-kept}]
end
old = JSON.parse(File.read("#{out}/members.json")) + JSON.parse(File.read("#{out}/joined.json")).select { _1["result"] }
previous = old.map { _1.values_at("owner","name") }
raise unless (previous-on.keys).empty?
extra = (eligible & on.keys) - previous
p extra.size
proofs = base.map do |(key,_)|
  helpers = on.filter_map do |(owner,name),type|
    [name.to_sym,{id:"helper/#{owner}##{name}",types:type.split(" | ")}] if owner == key.first
  end.to_h
  plan = Selection.new(helpers:helpers).result(nodes.fetch(key))
  raise unless plan[:type] == on.fetch(key)
  [key,plan]
end
File.write("#{out}/impact.json",JSON.pretty_generate({proofs:,base:,controls:,extra:,accepted:false,
  sites:rows.map { _1.values_at("owner","name","path","sha","byte") }}))
direct = extra.select { Selection.new.result(nodes.fetch(_1))[:type] }
raise unless rows.select { extra.include?(_1.values_at("owner","name")) }.all? { _1["apis"].empty? && _1["type"] }
p [direct.size,extra-direct]
