# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
flow = DeliveryState.new("#{out}/overlay",controllers:true)
%w[scarp steep].product(%w[before after]).each do |checker,mode|
  ENV["GROUP_FILTERS"] = mode == "after" ? "1" : "0"
  files = Dir.glob("#{out}/#{checker}-#{mode}/*/report.json").sort
  raise if files.empty?
  files.each do |file|
    data = JSON.parse(File.read(file))
    p = data["positions"]
    {"branches"=>ConstructorBranches.solve(flow.rows,p),
     "open_normal"=>OpenNormal.solve(flow.rows,p),
     "group_tap"=>GroupTap.solve(flow.rows,flow.facts.fetch("models"),p)}.each do |label,(state,proof)|
      saved = data["evidence"].find { _1["group"] == label }
      raise "#{file} #{label}" unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([state.to_a,proof]))
    end
  end
  puts "#{checker} #{mode}: #{files.size}"
end
