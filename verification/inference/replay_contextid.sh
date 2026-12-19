#!/usr/bin/env bash
# Reuse guard-dispatch fixture and its unchanged fixed baseline
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
source <(sed -n '/^export PARAM_CLOSED/,/^export PARTITION_NEW/p' "$dir/replay_constructor_hosts.sh")
export CONTEXT_IDENTITY=1
mode=${2:-holdid}
case "$mode" in
  holdid) export HOLD_NARROW=1 ;;
  genericid) export GENERIC_IDENTITY=1 ;;
  splitid) export SPLIT_IDENTITY=1 ;;
  contextid) ;;
  *) exit 2 ;;
esac
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
done
ruby "$dir/delivery_audit.rb" "$out" partition $mode "$out/$mode-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-partition" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-$mode-pos.json"
  if [[ $mode == holdid ]];then
    bundle exec ruby -Ilib "$dir/identity_exit_test.rb" "$root" "$final/report.json"
  fi
done
cmp "$out/scarp-$mode-pos.json" "$out/steep-$mode-pos.json"
