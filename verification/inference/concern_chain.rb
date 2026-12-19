# frozen_string_literal: true
require_relative "concern_links"

module ConcernChain
  module_function

  # Each round reads only complete results from the previous round.
  def solve(mod,nodes,hosts,**facts)
    defs = nodes.reject(&:receiver).group_by(&:name).select { |_,defs| defs.one? }.transform_values(&:first)
    done = {}
    loop do
      added = {}
      defs.each do |name,fn|
        next if done.key?(name)
        parents = {}
        claim = ConcernLinks.derive(mod,fn,hosts,**facts) do |host,node,edges,_|
          parent = done[node.name]
          next unless parent && host.public_method_defined?(node.name) &&
            host.instance_method(node.name).owner.equal?(mod)
          context = parent[:contexts].fetch(host.name)
          types = context[:types].map { Object.const_get(_1,false) }
          parents[node.name] = parent
          edges << [mod.name,node.name,:helper,context[:types],node.location.start_offset,
            host.instance_method(node.name).source_location,node.location.end_offset]
          [types,context[:nullable]]
        end
        added[name] = claim.merge(parents:) if claim && claim[:rbs]
      end
      break if added.empty?
      done.merge!(added)
    end
    done
  end
end
