#!/usr/bin/env bash
# Inputs replay_all, replay_jobs, join_jobs, fresh output.
set -eu
dir="$(cd "$(dirname "$0")" && pwd)"
app="$2/app"
source="$3/scarp/stage1/sig"
out="$4"
mkdir "$out"
bundle exec ruby "$dir/expression_domains.rb" "$app" "$source" "$1/local/exports.json" "$out/macro"
for mode in first all; do
  if [ "$mode" = first ]; then export PLUCK_ONLY=1; else unset PLUCK_ONLY; fi
  bundle exec ruby "$dir/job_pluck.rb" "$app" "$out/macro/sig" "$2/attributes.json" "$out/$mode"
done
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$source" "$out/macro/sig" "$out/first/sig" "$out/all/sig"
done
ruby -rjson - "$out" <<'RUBY'
%w[scarp steep].each do |checker|
  prior = {}
  JSON.parse(File.read("#{ARGV.first}/#{checker}.json")).each do |report|
    raise unless report["calls"].length == 329 && report["entries"].empty? && report["calls"].all? { _1[1] == "typed" }
    concrete = report["calls"].zip(report["expressions"]).filter_map { |c,t| [c.first,t[1]] if t.first == "specified" }.tally
    raise if prior.any? { |k,n| concrete.fetch(k,0) < n }
    p [checker,concrete.values.sum]
    prior = concrete
  end
end
RUBY
