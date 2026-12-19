# frozen_string_literal: true
require "active_record"
require "sqlite3"
require_relative "spawn_bindings"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries)
class Entry < ActiveRecord::Base; end
rel = Entry.all
rel.singleton_class
path = ActiveRecord::QueryMethods.instance_method(:limit).source_location.first
proofs = SpawnBindings.build(rel,path)
p proofs.keys
raise if proofs.key?(:where) || proofs.key?(:or)
raise if ActiveRecord::Relation === rel.where
proofs.each_value { puts JSON.generate(SpawnBindings.current(rel,_1) || raise) }
{limit:[1],offset:[1],order:[:id],distinct:[],none:[],reverse_order:[]}.each do |selector,args|
  proof = proofs.fetch(selector)
  result = proof[:tokens].first.call(*args)
  raise unless result.is_a?(ActiveRecord::Relation) && result.model == Entry && !result.equal?(rel)
end
rel.define_singleton_method(:limit!) { |x| :changed }
raise if SpawnBindings.current(rel,proofs.fetch(:limit))
raise unless SpawnBindings.current(rel,proofs.fetch(:order))
raise unless rel.limit(2) == :changed
if ARGV.first
  ledger = File.readlines(ARGV.fetch(0)).grep(/^\{"owner/).map { JSON.parse(_1) }
  affected = proofs.values.select do |proof|
    ledger.any? do |item|
      item["owner"] == "::ActiveRecord::QueryMethods" && item["name"] == proof[:callee].to_s &&
        item.dig("origin","digest") == proof[:digest]
    end
  end
  p affected.map { _1[:method] }
end
