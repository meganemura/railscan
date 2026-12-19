#!/usr/bin/env bash
# Existing READER from replay_array_reader.sh, fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
export TASK_SCALARS=1 JOB_PREFIX=prefix JOB_FORWARD=1 JOB_EXIT=graph JOB_EMPTY=1 JOB_RECEIVER=split JOB_CTOR=on CTOR_ARRAY=1 CTOR_CACHE=1
for checker in scarp steep;do
  cp -r "$1/$checker-base" "$out/$checker-base"
  NULLABLE_READER=1 bash "$dir/delivery_run.sh" "$1/overlay" "$checker" state "$out/$checker-guard" >"$out/$checker-guard.log"
  bundle exec ruby -Ilib "$dir/reader_guard_test.rb" "$1/overlay" "$out/$checker-guard/5/report.json"
done
NULLABLE_READER=probe bash "$dir/delivery_run.sh" "$1/overlay" scarp state "$out/scarp-risk" >"$out/scarp-risk.log"
ruby "$dir/delivery_audit.rb" "$out" base guard "$out/guard.json"
ruby -rjson - "$out" <<'RB'
root = ARGV.first
audit = JSON.parse(File.read("#{root}/guard.json"))
raise unless audit["shared"].map(&:first) == [["::DiscountNotice","reader","record"]]
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
risk,base = %w[risk base].map { JSON.parse(File.read("#{root}/scarp-#{_1}/5/report.json")) }
added = risk["notes"] - base["notes"]
raise unless added.one? && added.first.include?("each")
RB
