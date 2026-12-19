# frozen_string_literal: true
require_relative "shop_recursive"
require_relative "rails_flow"
require_relative "flow_counts"
require_relative "finder_flow"

# This process only generates into disposable copies of the shop.
module ConditionalInputs
  def parameter_types(owner, method)
    return super if method.singleton
    INPUTS.fetch([owner,method.name], {}).merge(super)
  end
end

def snapshot(root)
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  raise unless Sigfactory::CLI.new(root:,stdout: StringIO.new).run(["rbs"]).zero?
  reader, facts = Sigfactory::CLI.new(root:).send(:prepare, frozen: true)
  raise unless reader && facts.types_from_bodies
  calls, notes = observations(reader)
  signatures = Dir.glob("sig/sigfactory/**/*.rbs", base: root).to_h do |file|
    [file, File.read(File.join(root,file))]
  end
  {defs: FlowCounts.new(root).score(signatures), results: JSON.parse(File.read("#{root}/.sigfactory/results.json")), calls:, notes: notes.to_a, signatures:}
end

raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mktmpdir do |dir|
  root = "#{dir}/shop"
  prepare(root)
  finder = JSON.parse(File.read(ENV.fetch("FINDER_BOOT"))) if ENV["FINDER_BOOT"]
  FinderFlow.install(root, finder, enable: false) if finder
  before = snapshot(root)
  flow = RailsFlow.new(root)
  INPUTS = finder ? {} : flow.hypotheses
  p INPUTS
  Sigfactory::Signatures::Writer.prepend(ConditionalInputs)
  # Rebuild from scratch. Only app sources, schema and configuration cross runs.
  second = "#{dir}/second"
  prepare(second)
  FinderFlow.install(second, finder, enable: true) if finder
  after = snapshot(second)
  other = RailsFlow.new(second)
  raise unless [flow.models,flow.sources,flow.edges] == [other.models,other.sources,other.edges]
  delta = after[:signatures].reject { |k,v| v == before[:signatures][k] }
  [before,after].each do |run|
    run[:signatures].select! { |k,_| delta.key?(k) }
    p run[:calls].map { _1[1] }.tally
    p run[:notes].sum(&:last)
  end
  File.write(ARGV.fetch(0), JSON.pretty_generate({
    grade: "conditional only", axioms: ["Rails column and association readers follow boot-generated RBS", "where belongs_to receives the associated record in the single model branch"],
    requires: ["all entries supply non-nil boot models matching all selectors", "direct assignments dominate reads, no rebinding or other writes", "stable dispatch, constant resolution, model universe and record branch of where"],
    revoke: "discard entire run on any change to sources, boot, schema, RBS, or entry contract",
    finder:, inputs: INPUTS.to_a, models: flow.models, sources: flow.sources, edges: flow.edges, before:, after:
  }))
end
