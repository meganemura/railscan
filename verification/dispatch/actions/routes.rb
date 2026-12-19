require_relative "route_rules"
root,out = ARGV
rows = JSON.parse(File.read("#{out}/report.json"))["rows"]
old = JSON.parse(File.read("#{out}/impact.json"))["base"].to_h
index = {}
trees = {}
rows.map { _1.values_at("path","sha") }.uniq.each do |path,sha|
  src = File.binread(File.join(root,path))
  raise unless Digest::SHA256.hexdigest(src) == sha
  tree = trees[path] = Prism.parse(src).value
  tree.statements.body.grep(Prism::ClassNode).each do |c|
    name = "::#{c.constant_path.slice}"
    next unless c.superclass && c.body
    defs = c.body.body.flat_map do |stmt|
      stmt = stmt.arguments.arguments.first if Prism::CallNode === stmt && [:private,:protected,:public].include?(stmt.name) && stmt.arguments
      Prism::DefNode === stmt && !stmt.receiver ? [stmt] : []
    end
    index[name] = index.key?(name) ? nil : {parent:"::#{c.superclass.slice}",id:"#{path}@#{sha}@#{c.location.start_offset}",defs:}
  end
end
counts = rows.map { _1.values_at("owner","name") }.tally
nodes = {}
rows.each do |r|
  k = r.values_at("owner","name")
  next if r["unsupported"] || counts[k] != 1 || old.key?(k)
  nodes[k] = trees[r["path"]].breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
end
solve = lambda do |off|
  result = {}
  loop do
    before = result.size
    nodes.each do |(owner,name),node|
      next if result.key?([owner,name])
      helpers = result.filter_map do |(o,m),v|
        [m.to_sym,{id:"helper/#{o}##{m}",types:v[:type].split(" | ")}] if o == owner
      end.to_h
      plan = Routes.new(index,owner,off,helpers).result(node)
      next unless plan[:type]
      decl = "def #{name}: () ?{ (?) -> untyped } -> (#{plan[:type]})"
      RBS::Parser.parse_signature("class X\n  #{decl}\nend")
      result[[owner,name]] = plan.merge(decl:,byte:node.name_loc.start_offset)
    end
    break if result.size == before
  end
  result
end
on = solve.call([])
p on.map { |k,v| [k,v[:type]] }
controls = [:params,:permit,:require,:expect,:local,:forward,:except,:blank?,:redirect_to,:to_i,:raise,:merge].to_h do |api|
  off = solve.call([api])
  [api,on.keys-off.keys]
end
p controls.transform_values(&:size)
raise unless solve.call([:params,:forward]).empty?
sites = rows.select { on.key?(_1.values_at("owner","name")) }.map { _1.slice("owner","name","path","sha","byte") }
File.write("#{out}/added.rbs",on.group_by { |k,_| k.first }.map do |owner,entries|
  (["class #{owner}"]+entries.map { |_,v| "  "+v[:decl] }+["end"]).join("\n")
end.join("\n")+"\n")
RBS::Parser.parse_signature(File.read("#{out}/added.rbs"))
File.write("#{out}/routes.json",JSON.pretty_generate({sites:,added:on.to_a,controls:,accepted:false,
  assumptions:["stable indexed hierarchy, no unindexed overrides or prepends","standard Rails request values and Parameters methods","no local rebinding via binding or callbacks","inherit report.json and selection premises"]}))
# For this fragment every token is necessary. Check that claim against
# independent clean solves before permitting selective invalidation.
def dependencies(plan)
  plan.fetch(:exits).flat_map { _1.fetch(:needs) }.map { _1.delete_prefix("control/") }
end
tokens = {params:"params",permit:"permit",require:"require",expect:"expect",local:"stable local",
  forward:"argument identity/",except:"Parameters/except",blank?:"Parameters/blank?",redirect_to:"redirect_to",
  to_i:"ordinary scalar to_i",raise:"Kernel.raise",merge:"Parameters/merge"}
tests = tokens.keys.combination(2).map do |pair|
  active = on.dup
  blocked = pair.map { tokens.fetch(_1) }
  loop do
    lost = active.select { |_,v| dependencies(v).any? { |d| blocked.any? { |prefix| d.start_with?(prefix) } } }.keys
    break if lost.empty?
    lost.each { |k| active.delete(k); blocked << "helper/#{k.join('#')}" }
  end
  clean = solve.call(pair)
  raise [pair,active.keys-clean.keys,clean.keys-active.keys].inspect unless active == clean
  [pair,active.keys]
end
File.write("#{out}/pairs.json",JSON.pretty_generate(tests))
