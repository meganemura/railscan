# frozen_string_literal: true
require_relative "delivery_state"
flow = DeliveryState.new(ARGV.first,controllers:true)
sites = JSON.parse(File.read(ARGV.last)).fetch("positions")
solve = ->(p) { ConstructorBranches.solve(flow.rows,p).first }
cast = ["::Money::Type",:return,:cast]
deserialize = ["::Money::Type",:return,:deserialize]
raise unless solve.call(sites) == {cast=>"::Money?",deserialize=>"::Money?"}
raise if solve.call(sites.reject { _1.first.last == "===" }).key?(cast)
raise unless solve.call(sites.reject { _1.first.last == "new" }).empty?
bad = sites.map { |loc,k,d,t| [loc,k,d,t == "::Money" ? "(::Money | nil)" : t] }
raise unless solve.call(bad).empty?
