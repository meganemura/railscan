require "active_support/all"
require "json"
root = ARGV.fetch(0)
load "#{root}/app/helpers/interval_helper.rb"
parser = Object.new.extend(IntervalHelper)
edges = JSON.parse(File.read("#{root}/interval65-proof.json")).fetch("edges")
targets = JSON.parse(File.read("#{root}/interval65-proof.json")).fetch("targets")
[nil,"UTC"].each do |zone|
  Time.use_zone(zone) do
    targets.each do |key,target|
      row = parser.time_interval("1#{key}")
      raise unless row[:intv].downcase == target
      method = row[:dur].public_method(target)
      edge = edges.fetch(target)
      raise unless method.owner.name == edge.fetch("owner") && method.original_name.to_s == edge.fetch("original")
      raise unless method.call.is_a?(ActiveSupport::Duration)
      time = IntervalHelper.interval_start(row)
      p [key,method.owner,target,time.class]
      raise unless [Time,ActiveSupport::TimeWithZone].include?(time.class)
    end
  end
end
raise unless IntervalHelper::TIME_INTERVALS.frozen?
IntervalHelper::TIME_INTERVALS.fetch("h").replace("Minute")
raise unless parser.time_interval("1h")[:intv] == "Minute"
