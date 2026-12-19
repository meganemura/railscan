# frozen_string_literal: true
require_relative "context_graph"

# Valid only for projection and literal update. No value-dependent branches.
class CompactGraph < ContextGraph
  def token(term)
    case term
    when Prism::SymbolNode then ["symbol",term.unescaped]
    when Prism::HashNode
      ["hash",term.elements.map { |p| [p.key.class.name,p.key.unescaped,literal(p.value)] }]
    when nil then nil
    else ["literal",literal(term) || raise]
    end
  end
end

app,source,data,attrs,out = ARGV
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
rows = Inventory.measure(app,"#{source}/sig")
lookup = ->(name) { rows.find { _1[:key].map(&:to_s) == ["::ContextChain","instance",name] } || raise }
route = lookup.call("route")
updates = lookup.call("via_updates")
parse = ->(s) { Prism.parse(s).value.statements.body.first }
queries = rows.filter_map do |row|
  [row,Array.new(row[:params].size)] if row[:key][1] == :instance && row[:decl]&.end_with?("-> untyped")
end
original = queries.size
100.times do |i|
  %w[:note :customer_id :missing].each { |k| queries << [route,[parse.call(i.to_s),parse.call(k)]] }
  ["{field_1: #{i}}","{field_1: '#{i}'}","{field_2: #{i}}"].each do |h|
    queries << [updates,[parse.call(h)]]
  end
end
queries.concat([[route,[nil,nil]],[updates,[nil]],[updates,[parse.call("nil")]]])
runs = [ContextGraph,CompactGraph].map do |klass|
  graph = klass.new(rows,reports,app,data,attrs)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  ids = queries.map { graph.visit(*_1) }
  results = graph.solve
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC)-start
  {engine:klass.name,nodes:graph.nodes.size,elapsed:,answers:results.values_at(*ids),ids:}
end
raise unless runs.first[:answers] == runs.last[:answers]
p runs.map { _1.slice(:engine,:nodes,:elapsed) }
p runs.last[:answers].drop(original).take(6)
raise unless runs.last[:nodes] < runs.first[:nodes]
File.write(out,JSON.pretty_generate({verified:false,original:,runs:,inputs:queries.map { |r,a| [r[:key],a.map { _1&.slice }] }}))
