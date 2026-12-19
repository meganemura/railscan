# frozen_string_literal: true
require "json"
out = ARGV.fetch(0)
keys = JSON.parse(File.read("#{out}/keys.json"))
calls = JSON.parse(File.read("#{out}/types.json"))
raise unless keys == [%w[Integer NilClass Integer Symbol],%w[Integer NilClass NilClass Symbol]]
raise unless calls.length == 10
raise unless File.read("#{out}/keys.tsv").split("\t",-1).map(&:strip) ==
  ["shipment","Tracking::Shipment","default","save!","","FactoryBot::Strategy::Create"]
value = {"Integer"=>".integer","NilClass"=>".null","Symbol"=>".foreign"}
type = {"::Integer"=>".integer","(::Integer | nil)"=>".optional","untyped"=>".hold"}
puts "import Key\nopen AppRBS.Key"
calls.each_slice(2).with_index do |(a,b),i|
  raise unless a == b && a.size == 4
  observations = keys.flat_map do |row|
    a.zip(row).map { |t,v| "(#{type.fetch(t)},#{value.fetch(v)})" }
  end
  failures = [1,5,1,2,0].fetch(i)
  puts <<~LEAN
    example : let pairs : List (Ty × Value) := [#{observations.join(",")}]
      (pairs.filter (fun p => !accepts p.1 p.2)).length = #{failures} := by decide +kernel
  LEAN
end
raise unless calls.last == %w[::Integer untyped untyped untyped]
