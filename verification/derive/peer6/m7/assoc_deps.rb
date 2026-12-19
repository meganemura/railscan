require "json"
require "digest"
dir = ARGV.fetch(0)
load_json = ->(n) { JSON.load_file("#{dir}/#{n}.json") }
raise unless Digest::SHA256.file("#{dir}/assoc_manifest.json").hexdigest == "e190ea3ff2b95f848720207b14e449539a7c95a5a588ec86d21ea864a9742c99"
members = load_json.call("assoc_manifest").fetch("manifest")
keys = members.map { |r| r.fetch("member").take(2).join("#").delete_prefix("::") }
index = ->(key) { raise key unless keys.count(key) == 1; keys.index(key) }
fields = {}
load_json.call("assoc").each do |f|
  key = "#{f.fetch('owner')}##{f.fetch('name')}"
  (f.fetch("names") - f.fetch("blocked")).each { |name| fields["#{f.fetch('owner')}##{name}"] = key }
end
load_json.call("poly").each do |f|
  owner, n = f.values_at("owner","name")
  [n,"#{n}=","reload_#{n}","reset_#{n}","#{n}_changed?","#{n}_previously_changed?"].each do |method|
    fields["#{owner}##{method}"] = "#{owner}##{n}"
  end
end
require_relative "assoc_edges"
links,supers,missing = AssocEdges.extract(dir,members,load_json.call("assoc"))
raise unless links.size == 11 && links.values.flatten.size == 18
external = missing.group_by(&:first).transform_values do |calls|
  calls.map { |_,_,recv,_,_,name| "external:#{recv || '?'}##{name}" }.uniq
end
links.each_key { |k| index.call(k) }
rules = members.each_with_index.flat_map do |m,i|
  key = keys.fetch(i)
  refs = links.fetch(key,[]).map(&index)
  m.fetch("origins").map do |origin|
    need = ["fragment:#{origin}","local:#{i}"]
    need << "binding:#{fields[key]}" if fields.key?(key)
    need << "binding:#{key}" if supers.include?(key)
    need.concat(external.fetch(key,[]))
    {head:i,refs:,need:}
  end
end
# Provide an order to Lean, checked there for support and closure.
def schedule(rules, cut)
  known = []
  ordered = []
  pending = rules
  loop do
    ready, pending = pending.partition { |r| (r[:need] & cut).empty? && (r[:refs] - known).empty? }
    break if ready.empty?
    ordered.concat(ready)
    known |= ready.map { |r| r[:head] }
  end
  # Never omit disabled or cyclic clauses. Lean checks closure on all.
  ordered + pending
end
sorted = schedule(rules,[])
cuts = [[]] + %w[fragment:dirty fragment:assoc binding:Comment#hat binding:Story#topic binding:Topic#headline fragment:open_hosts].map { |n| [n] }
cuts << %w[fragment:dirty fragment:assoc]
cuts << ["binding:ModNote#user"]
cuts += external.values.flatten.uniq.map { |name| [name] }
cuts += links.values.flatten.uniq.map { |k| ["local:#{index.call(k)}"] }
expected = cuts.map do |cut|
  live = []
  loop do
    more = rules.select { |r| (r[:need] & cut).empty? && (r[:refs] - live).empty? }.map { |r| r[:head] }.uniq
    break if more == live
    live = more
  end
  lost = (0...keys.size).to_a - live
  p [cut,lost.size] if cut.empty? || !cut.first.start_with?("local:")
  lost
end
File.write("#{dir}/assoc_rules.json", JSON.generate(sorted))
orders = cuts.map do |cut|
  order = schedule(sorted,cut)
  sorted.map { |r| order.index(r) }
end
File.write("#{dir}/assoc_order.json", JSON.generate(orders))
File.write("#{dir}/assoc_cuts.json", JSON.generate(cuts.zip(expected)))
