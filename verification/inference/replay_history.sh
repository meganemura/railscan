#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
bash "$dir/history_setup.sh" "$1" "$3"
out=$(realpath "$3")
app="$out/appcopy"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/history_examples.rb" "$out/inputs.json")
bundle exec ruby -Ilib "$dir/history_flow.rb" "$out" "$2/operation"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out"/{origin,generated,primary}/sig
done
PROBE=history_probes bundle exec ruby "$dir/product_consumers.rb" "$app" "$out/out" "$out"/{scarp,steep}.json
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker-after.json" "$out"/out/{0,1}/sig
done
ruby -rjson - "$out" <<'RB'
%w[scarp steep].each do |checker|
  before,after = ["","-after"].map { JSON.parse(File.read("#{ARGV.first}/#{checker}#{_1}.json")) }
  origin = before.shift
  raise unless origin.fetch("entries").empty?
  before.zip(after).each do |a,b|
    raise unless b.fetch("entries").empty? && a.fetch("calls") == b.fetch("calls") && a.fetch("expressions") == b.fetch("expressions")
    raise unless origin.fetch("calls") == a.fetch("calls")
  end
end
RB
