# frozen_string_literal: true

module ConcernContext
  module_function
  def lineage(owner,spaces)
    pending = [owner.delete_prefix("::")]
    seen = {}
    pending.each do |key|
      next if key == "ActionController::Base" || seen.key?(key)
      entries = spaces[key]
      return unless entries&.one?
      ns = entries.first
      seen[key] = ns
      pending.concat(ns.fetch("includes") + ns.fetch("prepends"))
      pending << ns["superclass"] if ns["superclass"]
    end
    seen
  end

  def value(node,row,positions,models,rows,spaces)
    graph = lineage(row[:key].first,spaces)
    return unless graph && graph.size > 1
    field = node.arguments&.arguments&.last
    return unless Prism::InstanceVariableReadNode === field
    writer = "#{field.name.to_s.delete_prefix('@')}="
    return if graph.values.any? { |ns| ns["defined_methods"].any? { _1["name"] == writer } }
    local = rows.select { _1[:key][1] == :instance && graph.key?(_1[:key].first.delete_prefix("::")) }
    if ENV["PARENT_CONTEXT"] == "1"
      # A missing callback body must not silently remove a possible writer.
      index = local.group_by { _1[:key] }
      graph.each do |name,ns|
        ns["defined_methods"].each do |m|
          next if m["singleton"]
          return unless index.fetch(["::#{name}",:instance,m["name"].to_sym],[]).one?
        end
      end
    end
    proof = CallbackContext.value(node,row,positions,models,rows,local)
    proof&.merge(lineage:graph.keys,dependencies:local.map { _1.values_at(:path,:sha) }.uniq)
  end
end
