# frozen_string_literal: true
require_relative "request_assignment"

# Scope is a request family identified by provenance, never a sample of values.
# GET alone cannot exclude a body, route defaults, or callback mutations.
class QueryBoundary < RequestAssignment
  NAME = "::sf_query_value"
  ALIAS = "type sf_query_value = ::String | nil | ::ActionController::Parameters | ::Array[sf_query_value]"
  REQUIRED = %i[standard_query_parser standard_parameters unmodified no_body_key no_route_key].freeze

  def self.build(controller,methods,scope)
    dispatch = [controller.instance_method(:params),ActionController::Parameters.instance_method(:[])].map do |method|
      "#{method.owner}##{method.name}"
    end
    facts = {}
    methods.each do |fn|
      queue = [fn]
      queue.each do |node|
        queue.concat(node.compact_child_nodes)
        next unless Prism::CallNode === node && node.name == :[] && node.arguments&.arguments&.one?
        key = node.arguments.arguments.first
        next unless Prism::SymbolNode === key
        field = key.unescaped
        next unless scope[:fields]&.include?(field) && REQUIRED.all? { scope[_1] == true }
        site = [["::#{controller.name}"],Digest::SHA256.hexdigest(fn.slice),node.location.start_offset,field]
        facts[site] = {context:scope,boot:scope[:boot],complete:true,dispatch:,types:[NAME],definition:ALIAS}
      end
    end
    new(facts)
  end

  def supported?(type)
    type == NAME
  end
end
