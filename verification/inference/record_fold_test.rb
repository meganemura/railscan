# frozen_string_literal: true
require_relative "record_fold"
require_relative "compound_bound"
facts = JSON.parse(File.read(ARGV.fetch(0)))
model = facts.fetch("models").find { _1["name"] == "LineItem" }
src = "rows.each_with_object({}) { |v,m| m[v.id] = {count: v.quantity, code: v.sku} }"
projection = %w[id quantity sku]
infer = lambda do |source=src,fields=projection,owner="Enumerable#each_with_object"|
  parsed = Prism.parse(source)
  raise unless parsed.success?
  RecordFold.derive(parsed.value.statements.body.first,model,fields,owner,saved:true)
end
proof = infer.call
raise unless proof[:result] == "::Hash[::Integer, { count: ::Integer, code: ::String }]"
value = RBS::Parser.parse_type(proof[:result]).args.last
raise unless CompoundBound.missing(value) == "{ count: ::Integer, code: ::String }?"
raise if infer.call(src,projection.drop(1)) || infer.call(src,projection,"Override")
raise if infer.call(src.sub("sku","unit_price"),projection+["unit_price"])
raise if infer.call(src.sub("code:", "count:")) || infer.call(src.sub("m[v.id]", "m.clear; m[v.id]"))
sku = model.fetch("attributes").find { _1["name"] == "sku" }
sku["null"] = true
raise unless infer.call[:result].include?("code: ::String?")
sku["reads"] = "::Money?"
raise if infer.call
raise unless proof[:reads].last.last["reads"] == "::String" && proof[:reads].last.last["null"] == false
puts JSON.generate(proof)

if ARGV[1]
  require_relative "delivery_state"
  root,file = ARGV.drop(1)
  flow = DeliveryState.new(root,controllers:true)
  storage = DeliveryPositions.declarations(flow.base)
  sites = JSON.parse(File.read(file)).fetch("positions")
  # Counterfactual edge only, no assertion that these fixtures are linked.
  slot = ["::SummaryHydrator",:instance,:@votes]
  solve = lambda do |type|
    claims,_ = HashBound.solve(flow.rows,storage.merge(slot=>[type]),sites,{})
    claims.select { |key,_| key.first == slot.first }
  end
  before = solve.call("::Hash[::Integer, untyped]")
  after = solve.call(proof[:result])
  raise unless before.keys.map(&:last) == [:apply_summary]
  added = after.keys - before.keys
  raise unless added.map(&:last).sort == [:apply_vote,:hydrate]
  raise unless added.all? { after.fetch(_1).last.to_h.fetch("current_vote") == CompoundBound.missing(value) }
  puts JSON.generate(added:)
end
