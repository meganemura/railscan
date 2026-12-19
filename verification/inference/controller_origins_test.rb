# frozen_string_literal: true
require_relative "controller_origins"

def speculate(row,api,nonlocal:false)
  nodes = [row[:fn]]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  sites = nodes.grep(Prism::CallNode).filter_map do |node|
    contract = api[node.name] or next
    [NormalTailGraph.site(row,node),contract.merge(complete:true,
      dependencies:["conditional controller ancestry and dispatch",*contract.fetch(:assumed)])]
  end.to_h
  proof = ControllerOrigins.derive(row,sites,nonlocal:)
  if proof
    proof[:paths].each do |path|
      next unless path[:site]
      raise if ControllerOrigins.derive(row,sites.except(path[:site]),nonlocal:)
    end
  end
  proof
end

api = ControllerOrigins.contracts(ARGV.fetch(0))
def demo(body,api)
  rows = NormalTailGraph.index({"demo"=>"class TestController; def index; #{body}; end; end"})
  speculate(rows.values.first,api)
end
raise unless demo('return redirect_to("/") if request; render plain: "ok"',api)[:types] == ["::Integer","::String"]
raise unless demo('if request; head :ok; end',api)[:types] == ["true","nil"]
["render stream: true","render plain: 3","render **opts","render opts","return external if test; head :ok",
 "other.render","redirect_to url if test; unknown"].each { |b| raise b if demo(b,api) }
if ARGV[1]
  files = Dir["#{ARGV[1]}/app/**/*.rb"].to_h { |p| [p,File.read(p)] }
  rows = NormalTailGraph.index(files)
  eligible = rows.values.select { |r| r[:path].include?("/app/controllers/") && r[:key][1] == :instance }
  proofs = eligible.filter_map { |row| speculate(row,api) }
  puts JSON.generate(eligible:eligible.size,derived:proofs.size,types:proofs.map { _1[:types] }.tally.to_a)
  proofs.each { puts JSON.generate(_1) }
end
raise unless demo('dest = [1].each { break "/ready" }; redirect_to dest',api)[:types] == ["::Integer"]
raise unless demo('value = [1].each { break :ok }; head value',api)[:types] == ["true"]
raise if demo('value = [1].each { return :cancel if flag; break :ok }; head value',api)
raise if demo('value = [1].each { break :ok }; value',api)
source = 'class TestController; def go; x = [1].each { return :cancel if flag; break :ok }; head x; end; end'
row = NormalTailGraph.index({"test"=>source}).values.first
proof = speculate(row,api,nonlocal:true)
raise unless proof[:types] == ["::Symbol","true"] && proof[:jumps].first[:nonlocal]
row = NormalTailGraph.index({"test"=>source.sub(":cancel","external")}).values.first
raise if speculate(row,api,nonlocal:true)
