#!/usr/bin/env bash
# GRAPH TUPLE CACHE OUT
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(realpath "$2/appcopy")
mkdir "$4"
out=$(realpath "$4")
cp -r "$1/base" "$out/base"
cp "$2/base/sig/column_views.rbs" "$out/base/sig/"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/base/$checker.json" "$out/base/sig"
done
for i in {0..3}; do
  for mode in strict demand; do
    ruby - "$dir/demand_flow.rb" "$app" "$out/base" "$3/data0.json" "$3/facts$i.json" "$out/$mode$i" "$mode" <<'RB'
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
system("bundle", "exec", "ruby", *ARGV, exception: true)
puts "#{ARGV[-2]} #{Process.clock_gettime(Process::CLOCK_MONOTONIC) - start} 欠測"
RB
  done
done
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{base,strict0,demand0,strict1,demand1,strict2,demand2,strict3,demand3}/sig
done
ruby -rjson - "$out" <<'RB'
out = ARGV.first
expected = [%w[ids mixed notes prices],[],%w[notes],[]]
projected = [expected.first,%w[ids mixed notes],%w[notes prices],%w[notes]]
[expected,projected].zip(%w[strict demand]).each do |groups,mode|
  groups.each_with_index do |names,i|
    changes = JSON.parse(File.read("#{out}/#{mode}#{i}/demand.json")).fetch("changes")
    raise unless changes.map { _1.fetch("key").last }.sort == names
  end
end
%w[scarp steep].each do |checker|
  reports = JSON.parse(File.read("#{out}/#{checker}.json"))
  raise unless reports.size == 9 && reports.all? { |r| r["entries"].empty? && r.values_at("calls","expressions","sources") == reports.first.values_at("calls","expressions","sources") }
end
RB
