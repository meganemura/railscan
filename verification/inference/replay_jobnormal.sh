#!/usr/bin/env bash
# Reuse guard-dispatch fixture and its unchanged fixed baseline
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
source <(sed -n '/^export PARAM_CLOSED/,/^export PARTITION_NEW/p' "$dir/replay_constructor_hosts.sh")
export CONTEXT_IDENTITY=1
mode=${2:-jobstorage}
export HOLD_NARROW=1 NORMAL_JOBS=1
case "$mode" in
  jobstorage) export NORMAL_STORAGE=1 ;;
  jobnormal) ;;
  *) exit 2 ;;
esac
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
done
ruby "$dir/delivery_audit.rb" "$out" holdid $mode "$out/$mode-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-holdid" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-$mode-pos.json"
  if [[ $mode == jobstorage ]];then
    bundle exec ruby -Ilib "$dir/identity_exit_test.rb" "$root" "$final/report.json"
  fi
done
cmp "$out/scarp-$mode-pos.json" "$out/steep-$mode-pos.json"
if [[ $mode == jobstorage ]];then ruby "$dir/job_normal_test.rb" "$out/$mode-audit.json";fi
