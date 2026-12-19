# frozen_string_literal: true
require "json"
require "prism"

# Compare the same boot and positions across variants of the Shop experiment.
raise unless [2,3].include?(ARGV.size)
samples = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
raise unless samples.map { |a,b,_| [a,b] }.uniq.one?
base = samples.first.first
classes = Prism.parse(base.fetch("source")).value.statements.body.grep(Prism::ClassNode)
raise unless classes.last.constant_path.slice == "Coupon"
methods = classes.last.body.body.grep(Prism::DefNode)
params = methods.to_h { |m| [m.name.to_s,m.parameters&.requireds.to_a.map { _1.name.to_s }] }
writes = methods.flat_map { _1.body.body.grep(Prism::InstanceVariableWriteNode) }.map { _1.name.to_s }.uniq
raise unless [params.size,params.values.flatten.size,writes.size] == (ENV["TX_CONSUMERS"] ? [34,22,2] : ENV["TX_POST"] ? [30,22,2] : [26,19,2])

def summarize(snapshot,rbs,params,writes,proof)
  slots = {}
  counts = Hash.new(0)
  params.each do |name,args|
    hits = snapshot.fetch("results").select { _1["name"] == name }
    raise unless hits.one?
    body = hits.first.fetch("body")
    solved = 0
    if body != "untyped"
      slots["return/#{name}"] = body
      solved += 1
    end
    args.each do |arg|
      next unless proof.dig(name,"parameter") == arg
      raise unless rbs.include?("def #{name}: [Result] (Result #{arg})")
      slots["input/#{name}/#{arg}"] = "Result"
      solved += 1
    end
    counts[solved.zero? ? :open : solved == args.size + 1 ? :full : :partial] += 1
  end
  writes.each do |name|
    type = rbs[/^  #{Regexp.escape(name)}: (.*)$/,1]
    slots[name] = type if type && !type.include?("untyped")
  end
  [slots,counts]
end

previous, = summarize(base.fetch("before"),base.fetch("raw"),params,writes,{})
raise unless previous.empty?
samples.each do |a,b,c|
  all = [a.fetch("before"),b.fetch("mid"),c.fetch("after")]
  raise unless all.all? { _1.fetch("failed").empty? }
  raise unless all.map { _1.fetch("diagnostics") }.uniq.one?
  raise unless all.map { |s| s.fetch("calls").map { _1.values_at("line","name","kind","reached") } }.uniq.one?
  slots,counts = summarize(all.last,c.fetch("candidate"),params,writes,c.fetch("proof"))
  raise unless slots.slice(*previous.keys) == previous
  puts JSON.generate(typed:slots.size,total:params.size+params.values.flatten.size+writes.size,methods:counts,added:slots.except(*previous.keys))
  previous = slots
end
