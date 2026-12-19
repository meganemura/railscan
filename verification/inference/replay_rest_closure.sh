#!/usr/bin/env bash
# Append a fresh comparison to replay_guarded_job.sh's completed output.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
export REST_JOB=1 REST_PUBLIC=1 REST_PERSISTED=1 SAVED_DELIVERY=1 SAVED_ASSOCIATION=1 REST_SLOTS=1 REST_MODELS=1 GUARDED_SAVE=1 REST_CLOSURE=1
for c in scarp steep;do
  bash "$dir/delivery_run.sh" "$out/overlay" "$c" rest_batch "$out/$c-ordered" >"$out/$c-ordered.log"
done
ruby "$dir/delivery_audit.rb" "$out" guard ordered "$out/ordered.json"
for c in scarp steep;do
  diff -qr "$out/$c-guard/5/sig" "$out/$c-ordered/4/sig"
  ruby -rjson - "$out/$c" <<'RB'
a,b = %w[guard/5 ordered/4].map { JSON.parse(File.read("#{ARGV.first}-#{_1}/report.json")) }
%w[positions notes state updated summary sources facts_sha].each { |key| raise key unless a.fetch(key) == b.fetch(key) }
fast = JSON.parse(File.read("#{ARGV.first}-ordered/3/report.json"))
raise unless fast["evidence"].any? { _1["closure"]&.any? }
RB
done
