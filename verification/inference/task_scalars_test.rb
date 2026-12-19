# frozen_string_literal: true
require_relative "task_deliveries"
require "tmpdir"
rows = TaskDeliveries.inventory(ARGV.fetch(0))
origin = rows.find { _1[:job] == "NotifyJob" }[:origins].fetch("minimum")
facts = JSON.parse(File.read("#{ARGV.first}/.sigfactory/facts.json"))["models"]
raise unless TaskScalars.resolve(origin,facts)[:domain] == "::Integer"
raise if TaskScalars.resolve(origin.merge(column:"code"),facts)
raise if TaskScalars.resolve(origin.merge(table:"other"),facts)
Dir.mktmpdir do |root|
  file = "#{root}/Rakefile"
  original = File.read("#{ARGV.first}/lib/tasks/archive.rake")
  [original.sub('["upper"]','["other"]'),original.sub('MAX(percent)','MAX(code) + 1'),
   original.sub('    Coupon.newest_first.find_each','    threshold = external; Coupon.newest_first.find_each'),
   original.sub('    Coupon.newest_first.find_each','    mutate!; Coupon.newest_first.find_each')].each do |input|
    raise if input == original
    File.write(file,input)
    raise if TaskDeliveries.inventory(root).find { _1[:job] == "NotifyJob" }[:origins].key?("minimum")
  end
end
