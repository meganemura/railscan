#!/usr/bin/env bash
# Reuse guard-dispatch fixture and its unchanged fixed baseline
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
source <(sed -n '/^export PARAM_CLOSED/,/^export PARTITION_NEW/p' "$dir/replay_constructor_hosts.sh")
export CONTEXT_IDENTITY=1
mode=reused
export REUSE_JOBS=1
export HOLD_NARROW=1 NORMAL_JOBS=1
export NORMAL_STORAGE=1 MERGE_REST=1 REST_PERSISTED=1 SAVED_DELIVERY=1 SAVED_ASSOCIATION=1 REST_SLOTS=1 REST_MODELS=1 GUARDED_SAVE=1 REST_CLOSURE=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
done
ruby "$dir/delivery_audit.rb" "$out" mergedrest $mode "$out/$mode-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-mergedrest" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-$mode-pos.json"
  if [[ $mode == reused ]];then
    bundle exec ruby -Ilib "$dir/identity_exit_test.rb" "$root" "$final/report.json"
  fi
done
cmp "$out/scarp-$mode-pos.json" "$out/steep-$mode-pos.json"
bundle exec ruby -Ilib "$dir/job_view_test.rb" "$root"
for checker in scarp steep;do
  diff -qr "$out/$checker-mergedrest" "$out/$checker-reused"
done
