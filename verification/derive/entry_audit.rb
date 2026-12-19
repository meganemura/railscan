# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
both = %w[scarp steep].map do |name|
  reports = JSON.parse(File.read("#{dir}/#{name}-entry.json"))
  raise unless reports.length == 4
  reports.each_with_index.map do |r,i|
    calls = r.fetch("calls")
    raise unless calls.size == 22 && calls.count { _1[1]=="typed" } == [20,18,8,22].fetch(i)
    send_rows = calls.select { _1.first.last == "perform" }
    raise unless send_rows.size == 9
    missing = send_rows.reject { _1[1]=="typed" }.map { _1.first[1]["line"] }.sort
    raise unless missing == [[9],[2,9],[1,3,4,5,6,8,9],[]].fetch(i)
    raise unless r["entries"].size == missing.size
    [calls.to_h { |k,t,d| [k,[t,d]] },r["entries"].sort]
  end
end
raise unless both[0] == both[1]
puts "Both readers agree on all 22 probe positions in each arm"
