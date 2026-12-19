# frozen_string_literal: true
require_relative "result_graph"
require_relative "yield_returns"
require_relative "job_forward"

module YieldCycle
  module_function
  def seeds(local,positions,models,index)
    origins = {}
    local.each do |row|
      body = row[:node].body
      next unless Prism::StatementsNode === body && !row[:node].parameters
      body.body.each do |call|
        next unless Prism::CallNode === call && call.name == :find_each && !call.arguments &&
          Prism::ConstantReadNode === call.receiver && Prism::BlockNode === call.block
        model = "::#{call.receiver.name}"
        next unless models.one? { _1 == model } && ArrayReader.reached?(positions,row[:path],call,"#{model}.find_each")
        declarations = index.fetch([model,:singleton,:find_each],[])
        next unless declarations.one?
        path,member = declarations.first
        blocks = member.overloads.filter_map { _1.method_type.block }
        next unless blocks.one? && blocks.first.type.required_positionals.size == 1 &&
          blocks.first.type.required_positionals.first.type.to_s == model
        site = ArrayReader.block_site(row,call)
        next unless site && ArrayReader.reached?(positions,row[:path],call.block.body.body.first,"#{row[:key].first}##{site[:callee]}")
        origins[site] = {model:,path:,signature:member.location.source,source:row.values_at(:path,:sha)}
      end
    end
    origins
  end

  def solve(rows,spaces,positions,models,index,updates,proof)
    rows.group_by { _1[:key].take(2) }.each do |(owner,kind),local|
      next unless kind == :instance
      space = spaces[owner.delete_prefix("::")]
      next unless space&.one?
      origins = seeds(local,positions,models,index)
      next if origins.empty?
      # JobForward validates the private dispatch inventory. The placeholder
      # is a reachability marker only. Rebuild each equation with its own seeds.
      valid,edges = JobForward.solve(owner,local,space.first,positions,true,entry:origins.keys)
      graph = valid.keys.to_h do |name|
        incoming = edges.select { _1[:callee] == name && !_1[:separate_dispatch] }
        external,internal = incoming.partition { _1[:entry] }
        [name,Inference::Equation.new(external.map { origins.fetch(_1[:entry])[:model] },internal.map { _1[:caller] },[])]
      end
      answers = Inference::ResultGraph.new(graph).solve
      answers.each do |name,result|
        next unless result.settled?
        updates[[owner,:forward,name]] = result.values.to_a.sort.join(" | ")
      end
      YieldReturns.solve(owner,local,answers,positions,updates,proof) if ENV["YIELD_RETURNS"] == "1"
      proof << {owner:,entries:origins.to_a,edges:,equations:graph.transform_values(&:to_h),
        requires:"standard find_each block, closed private dispatch, no external send, callback or hidden callers"}
    end
  end
end
