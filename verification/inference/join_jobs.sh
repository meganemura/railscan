#!/usr/bin/env bash
# Inputs: replay_all output, extend_calls output, replay_jobs output, fresh directory
set -eu
dir="$(cd "$(dirname "$0")" && pwd)"
prior=$(head -1 "$1/setup.log")
contexts=$2/contexts
run=$3
app=$run/app
out=$4
mkdir "$out"
unset DATABASE_URL
export RAILS_ENV=development
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  # The earlier unknown-input control has its own fact snapshot.
  # Regenerate from the normal application before preparing CLI annotations.
  bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.fetch(0));exit Sigfactory::CLI.new.run(["rbs"])' "$app"
  diff -qr "$app/sig/sigfactory" "$run/$checker-baseline-normal/sig"
  result=$out/$checker
  bundle exec ruby -Ilib "$dir/job_join.rb" "$prior" "$contexts" "$app" "$app/sig/sigfactory" "$run/$checker-normal-report" "$result"
  NOTED=1 bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$result/calls.json" "$app/sig/sigfactory" "$result/stage0/sig" "$result/stage1/sig"
  bundle exec ruby -rjson -e '
    raw,old,current = JSON.parse(File.read(ARGV.fetch(0)))
    raise unless current["lost"].empty? && current["new_notes"].empty?
    raise unless (old["added"] - current["added"]).empty?
    raise unless (current["entries"] - old["entries"]).empty?
  ' "$result/calls.json"
done
diff -qr "$out/scarp/stage1/sig" "$out/steep/stage1/sig"
