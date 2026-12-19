# frozen_string_literal: true
# A sibling definition can be disjoint; an omitted descendant, an
# anonymous winner or an inherited override cannot be discharged.
require "set"
require_relative "gateway_coverage"
space = Struct.new(:name,:defined_methods,:generated_methods)
facts = Struct.new(:namespaces,:patches).new(%w[Base Child Sibling].map { space.new(_1,[],[]) },[])
writer = Object.new
def writer.lineage(names)
  names == ["Child"] ? %w[Child Base] : names
end
cover = GatewayCoverage.new(facts,writer)
cover.record("Framework","redirect",["Sibling"])
site = -> { cover.check("::Base",:redirect,"::Framework") }
good = {"redirect"=>[["Framework","redirect"]]}
cover.lookup = {"Base"=>good,"Child"=>good,"Sibling"=>{"redirect"=>[["Sibling","redirect"]]}}
raise unless site.call.fetch(:ahead) == ["Sibling"]
[nil, {}, {"redirect"=>[]}, {"redirect"=>[[nil,"redirect"]]}, {"redirect"=>[["Child","redirect"]]},
 {"redirect"=>[["Framework","another"]]}].each do |other|
  cover.lookup = {"Base"=>good,"Child"=>other}
  raise if site.call
end
cover.lookup = {"Base"=>good,"Child"=>good}
cover.record("Framework","redirect",["Child"])
raise if site.call
cover.record("Framework","redirect",["Unknown"])
raise if site.call
puts "coverage checks ok"
