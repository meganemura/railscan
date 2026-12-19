require_relative "sites"
require_relative "../../../tmp/two/result_graph"

# Sensitivity study, not a producer of boot, scope or lookup facts.
# Inputs name unresolved prerequisites in a supplied complete dependency graph.
module Withdraw
  module_function
  def graph(report,names)
    edges = {}
    names.each do |selector,model|
      calls = report[:calls].select { _1[:selector].to_s == selector }
      defs = report[:defs].select { _1[:selector].to_s == selector }
      raise unless defs.one? && defs.first[:owner] == model && calls.any?
      links = []
      calls.each do |call|
        key = [call[:path],*call[:message]].join("@")
        if call[:factory]
          producer = "#{call[:path]}@#{call[:origin][1]}"
          edges["factory/#{producer}"] = ["strategy/#{call[:factory]}","producer_scope/#{producer}"]
          prior = report[:calls].select do |other|
            other[:path] == call[:path] && call[:interval].include?([other[:selector],other[:position]])
          end
          # Require the earlier call's effect summary to remain justified.
          dependencies = prior.map { |x| "execution/#{[x[:path],*x[:message]].join('@')}" }
          edges["receiver/#{key}"] = ["factory/#{producer}","interval/#{key}",*dependencies]
        else
          edges["receiver/#{key}"] = ["nonfactory_origin/#{key}"]
        end
        edges["dispatch/#{key}"] = ["receiver/#{key}","scope/#{key}","lookup/#{key}","definition/#{selector}"]
        edges["execution/#{key}"] = ["dispatch/#{key}","effects/#{key}"]
        edges["result/#{key}"] = ["execution/#{key}","body_contract/#{selector}"]
        # Include candidate destination even when the old method resolves.
        edges["edit/#{key}"] = ["execution/#{key}","destination/#{key}"]
        links << "edit/#{key}"
      end
      edges["rename/#{selector}"] = links + ["inventory/#{selector}","reflection/#{selector}"]
    end
    edges
  end

  # Propagate gap sets using the existing solver. The seed is readiness
  # of one prerequisite, never a Ruby type. Do not issue signatures.
  def assess(edges,unresolved)
    leaves = edges.values.flatten.uniq - edges.keys
    raise unless (unresolved.keys - leaves).empty?
    eq = edges.transform_values { Inference::Equation.new([], _1, []) }
    leaves.each do |k|
      eq[k] = Inference::Equation.new([:input],[],unresolved.key?(k) ? [[k,unresolved.fetch(k)]] : [])
    end
    answers = Inference::ResultGraph.new(eq).solve
    edges.keys.to_h { |k| [k, answers.fetch(k).gaps.to_a] }
  end
end
return unless $PROGRAM_NAME == __FILE__
names = JSON.parse(File.read(ARGV[1]))
report = Sites.scan(ARGV[0],names)
raise unless report[:gaps].empty?
edges = Withdraw.graph(report,names)
leaves = edges.values.flatten.uniq - edges.keys
open_world = Withdraw.assess(edges,leaves.to_h { [_1,:not_supplied] })
raise unless open_world.values.none?(&:empty?)
# Counterfactual control: vary exactly one supplied fact, no app approvals.
clean = Withdraw.assess(edges,{})
raise unless clean.values.all?(&:empty?)
deltas = leaves.to_h do |key|
  held = Withdraw.assess(edges,key=>:withdrawn).reject { |_,v| v.empty? }.keys
  raise if held.empty?
  [key,held]
end
calls = edges.keys.grep(%r{^dispatch/})
calls.each do |call|
  key = call.delete_prefix("dispatch/")
  scoped = deltas.fetch("scope/#{key}")
  rename = scoped.grep(%r{^rename/})
  raise unless rename.one? && ([call,"execution/#{key}","result/#{key}","edit/#{key}"] - scoped).empty?
  raise unless deltas.fetch("destination/#{key}").sort == ["edit/#{key}",*rename].sort
  raise unless Withdraw.assess(edges,{}) == clean
end
coupled = deltas.select { |k,v| k.start_with?("scope/") && v.grep(%r{^dispatch/}).size > 1 }
warn coupled.keys.inspect
warn [calls.size,leaves.size,edges.size,deltas.fetch("strategy/user").grep(%r{^rename/})].inspect
puts JSON.generate(manifest:report[:manifest],edges:,unresolved:open_world,sensitivity:deltas,accepted:false)
