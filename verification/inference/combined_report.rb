# frozen_string_literal: true
require File.expand_path("verification/derive/inventory")
app,dir = ARGV
a,b = %w[base wide].map { Inventory.measure(app,"#{dir}/#{_1}/sig") }
raise unless a.size == b.size
slots = a.zip(b).flat_map do |x,y|
  raise unless x.values_at(:key,:sha,:site,:slots) == y.values_at(:key,:sha,:site,:slots)
  x.fetch(:types).zip(y.fetch(:types)).each_with_index.map do |(before,after),i|
    raise if Inventory.concrete?(before) && !Inventory.concrete?(after)
    {path:x[:path],site:x[:site],key:x[:key],index:i,kind:(i == x[:types].length-1 ? :return : :argument),before:,after:}
  end
end
checks = %w[scarp steep].map do |checker|
  base,final = JSON.parse(File.read("#{dir}/#{checker}.json"))
  raise unless [base,final].all? { _1["entries"].empty? }
  raise unless base["calls"].map(&:first).tally == final["calls"].map(&:first).tally
  raise unless (base["calls"].select { _1[1]=="typed" } - final["calls"]).empty?
  before,after = [base,final].map { |r| r["calls"].zip(r["expressions"]).select { |c,e| e.first == "specified" }.map { _1.first.first } }
  raise unless (before-after).empty?
  unresolved = final["calls"].reject { _1[1] == "typed" }.map(&:first)
  {checker:,unresolved:,added:final["added"],specified:after-before}
end
gains = slots.select { !Inventory.concrete?(_1[:before]) && Inventory.concrete?(_1[:after]) }
p [gains.map { _1[:kind] }.tally,gains.count { _1[:after]=="Input" }, checks.map { _1[:unresolved].size }]
File.write("#{dir}/delta.json",JSON.pretty_generate({verified:false,slots:,checks:}))
