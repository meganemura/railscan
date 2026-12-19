# frozen_string_literal: true
require "json"

runs = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
raise unless runs.size == 2
def names(row)
  row.fetch("client").scan(/def (\w+): .* -> (.*)$/).to_h.reject { |_,t| t.include?("untyped") }
end
def sites(row)
  row.fetch("calls").map { |x| x.values_at("line","name","kind") }.sort
end
runs.each do |witness, signatures, *rounds|
  raise unless witness.fetch("proof").fetch("result") == %w[nil Value0]
  raise unless rounds.all? { _1.fetch("diagnostics").empty? }
  base,final = rounds.first,rounds.last
  raise unless base.fetch("mode") == "base" && final.fetch("mode") == "public"
  raise unless signatures.fetch("report") == base.fetch("client") && names(base).empty?
  raise unless rounds.map { |row| sites(row).map { _1.take(2) } }.uniq.size == 1
  raise unless (sites(base).select { _1.last == "typed" } - sites(final)).empty?
  target = %w[count counts total]
  target += %w[label names] unless ENV["EXTERNAL"]
  target += %w[labels widths] if ENV["MAP"] && !ENV["EXTERNAL"]
  raise unless names(final).keys.sort == target.sort
  raise unless final.fetch("client") == rounds[-2].fetch("client")
  raise unless final.fetch("check") == final.fetch("client")
  if ENV["EXTERNAL"] || !ENV["MAP"]
    raise unless rounds.all? { _1.fetch("maps").empty? }
  else
    raise unless rounds[-2].fetch("maps").keys.sort == %w[labels widths]
    raise unless names(final).values_at("labels","widths") == %w[::Array[::String] ::Array[::Integer]]
  end
  p [names(final),[base,final].map { |r| sites(r).map(&:last).tally }]
end
raise unless runs.map { |rows| rows.map { _1.slice("mode","i","client","check","maps","diagnostics") } }.uniq.one?
