#!/usr/bin/env bash
# Synthetic replay only. Inputs replay_jobs, replay_relations, fresh output.
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$3"
run=$(realpath "$3")
app="$run/app"
ruby "$dir/relation_callers.rb" "$1/app" "$app"
SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app"
cp -r "$2/guard" "$run/base"
cp "$app/sig/sigfactory/revenue.rbs" "$run/base/sig/"
cp "$app/sig/sigfactory/aggregate_examples.rbs" "$run/base/sig/"
diff -qr -x revenue.rbs -x aggregate_examples.rbs "$2/app/sig/sigfactory" "$app/sig/sigfactory"
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  path="$run/$checker"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$path.json" "$run/base/sig"
  bundle exec ruby "$dir/relation_summaries.rb" "$app" "$path.json" "$1/attributes.json" "$run/base/sig" "$path"
  bundle exec ruby "$dir/relation_protocols.rb" "$app" "$path.json" "$1/attributes.json" "$path/sig" "$path-generic"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$path/audit.json" "$run/base/sig" "$path/sig" "$path-generic/sig"
  bundle exec ruby "$dir/slot_matrix.rb" "$app" "$path/slots.json" "$run/base/sig" "$path/sig"
  ruby -rjson -e '
    reports = JSON.parse(File.read(ARGV.first))
    reports.each do |r|
      raise unless r["lost"].empty? && r["entries"] == reports.first["entries"]
      p r["expressions"].count { |grade,type,*| grade == "specified" && type != "T" }
    end
  ' "$path/audit.json"
done
diff -qr "$run/scarp-generic/sig" "$run/steep-generic/sig"
(cd "$app"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r./config/environment "$dir/relation_caller_runtime.rb" "$run/scarp/proof.json")
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  path="$run/$checker"
  bundle exec ruby "$dir/group_interfaces.rb" "$app" "$path.json" "$1/attributes.json" "$path-generic/sig" "$path-group"
  bundle exec ruby "$dir/filter_interfaces.rb" "$app" "$path/proof.json" "$path-generic/protocols.json" "$path-group/sig" "$path-fresh"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$path-fresh/audit.json" "$path-generic/sig" "$path-fresh/sig"
  ruby "$dir/query_check.rb" "$path-fresh/audit.json"
done
diff -qr "$run/scarp-fresh/sig" "$run/steep-fresh/sig"
