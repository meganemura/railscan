# frozen_string_literal: true
# Only compare source patterns. Do not count this as a verified app type.
require_relative "frozen_gateway"
paths = Dir.glob(File.join(ARGV.fetch(0),"**/*.rb")).sort
raise if paths.empty?
paths.each do |path|
  program = File.read(path)
  tree = Prism.parse(program)
  raise path unless tree.success?
  nodes = [tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  sites = nodes.grep(Prism::CallNode).select { _1.name == :fetch }
  relation = FrozenGateway.relation(program)
  raise path if relation && relation[:sites].values.sort != sites.map { _1.location.start_offset }.sort
  candidate = FrozenGateway.emit(relation,storage: :partial) if relation
  puts JSON.generate(file:path,sites:sites.map { _1.location.start_line },relation:,candidate:)
end
