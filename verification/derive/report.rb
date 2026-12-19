# frozen_string_literal: true
require_relative "inventory"
out = ARGV.fetch(0)
before,after,plans = %w[before after plan].map { JSON.parse(File.read("#{out}/#{_1}.json")) }
raise unless before.map { _1["site"] } == after.map { _1["site"] }
result = JSON.parse(File.readlines("#{out}/results.json").last).to_h
positions = before.zip(after).flat_map do |a,b|
  raise unless a.fetch_values("key","path","sha","params") == b.fetch_values("key","path","sha","params")
  a.fetch("slots").times.map do |i|
    id = [a["path"],a["site"][1],i].join("@")
    from,to = [a,b].map { _1["types"]&.at(i) || "untyped" }
    plan = plans.find { _1["id"] == id }
    kind = i == a["slots"]-1 ? "return" : "input"
    status = if from != to
      raise id unless plan && result[id] && Inventory.concrete?(to) && !Inventory.concrete?(from)
      plan["deps"].include?("body-only/direct initialize result") ? "body" : "conditional"
    elsif Inventory.concrete?(from)
      "baseline"
    else
      "open"
    end
    {id:id,owner:a["key"],kind:kind,param:a["params"][i],from:from,to:to,status:status,rule:plan&.dig("rule")}
  end
end
raise unless positions.map { _1[:id] }.uniq.size == positions.size
File.write("#{out}/positions.json",JSON.pretty_generate(positions))
puts JSON.generate(positions.group_by { _1[:kind] }.transform_values { _1.map { |r| r[:status] }.tally })
