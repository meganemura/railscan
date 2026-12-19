# frozen_string_literal: true
require "json"
require "open3"
dir = ARGV.fetch(0)
base = JSON.parse(File.read("#{dir}/checked/batch.json")).first
cases = [base]
%w[sqlSum sqlMax].each do |rule|
  idx = base.fetch("slots").index { _1["rule"] == rule } or raise
  paths = base["slots"][idx].fetch("paths")
  raise unless paths.size == 3
  variants = paths.each_index.map { |i| paths.reject.with_index { |_,j| i == j } }
  variants << [paths.first,paths.first,paths.last]
  variants << paths.reverse
  variants << paths.map { _1.merge("seed"=>"grouped") }
  variants.each do |rows|
    slots = base["slots"].dup
    slots[idx] = slots[idx].merge("paths"=>rows)
    cases << base.merge("slots"=>slots)
  end
end
file = "#{dir}/sql-controls.json"
File.write(file,JSON.generate(cases))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Composition.lean","check",file)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]+[false]*12
puts "Two SQL rules, twelve path mutations rejected"
