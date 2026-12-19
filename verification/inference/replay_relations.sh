#!/usr/bin/env bash
# Inputs: replay_jobs, job_expressions, fresh output. Synthetic fixtures only.
set -eu
export RAILS_ENV=development
unset DATABASE_URL
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$3"
run=$(realpath "$3")
app="$run/app"
ruby "$dir/relation_fixture.rb" "$1/app" "$app"
SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app"
bundle exec ruby "$dir/job_pluck.rb" "$app" "$2/macro/sig" "$1/attributes.json" "$run/guard"
for checker in scarp steep; do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$run/$checker.json" "$run/guard/sig"
  bundle exec ruby "$dir/relation_states.rb" "$app" "$run/$checker.json" "$1/attributes.json" "$run/$checker-states.json"
done
ruby -rjson - "$run" <<'RUBY'
states = %w[scarp steep].map do |checker|
  JSON.parse(File.read("#{ARGV.first}/#{checker}-states.json")).fetch("rows").map { _1.values_at("site","state","type") }.sort
end
raise unless states.uniq.one?
raise unless states.first.map { _1[1] }.tally == {"plain"=>10,"grouped"=>4,"unknown"=>2}
RUBY
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/relation_runtime.rb" "$run/scarp-states.json" "$run/runtime.json")
ruby -rjson - "$run" <<'RUBY'
%w[scarp steep].each do |checker|
  baseline = JSON.parse(File.read("#{ARGV.first}/#{checker}.json")).first
  report = JSON.parse(File.read("#{ARGV.first}/#{checker}-states.json"))
  raise unless baseline["entries"] == report["diagnostics"]
  sites = baseline["calls"].zip(baseline["expressions"]).to_h do |(pos,_,_),expr|
    path,a,b,name = pos
    [[path,*a.values_at("line","column"),*b.values_at("line","column"),name],expr.first]
  end
  raise unless report["rows"].all? { sites.fetch(_1["site"]) != "specified" }
  puts [checker,baseline["calls"].length,baseline["expressions"].count { _1.first == "specified" },report["rows"].count { _1["type"] }].inspect
end
RUBY
