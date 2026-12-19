# frozen_string_literal: true
# Removing independent evidence for either edge must revoke the path.
require "test_helper"
require_relative "gateway_boot"
facts = Shop.facts
table = GatewayBoot.table(facts,Shop.declarations)
owner = GatewayBoot.getters(table).fetch(:errors)
raise unless owner == "::ActiveModel::Validations"
receiver = table.fetch([owner,:errors]).split.last
edges = [[owner,:errors],[receiver,:add]]
p edges.map { |key| table.fetch(key) }
edges.each do |edge|
  rest = facts.typed_methods.reject { ["::#{_1.owner}",_1.name.to_sym] == edge }
  reduced = GatewayBoot.table(facts.with(typed_methods:rest),Shop.declarations)
  raise if reduced.key?(edge)
end
