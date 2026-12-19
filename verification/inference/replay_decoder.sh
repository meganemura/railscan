#!/usr/bin/env bash
# Reuse guard-dispatch fixture and its unchanged fixed baseline
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
source <(sed -n '/^export PARAM_CLOSED/,/^export PARTITION_NEW/p' "$dir/replay_constructor_hosts.sh")
export CONTEXT_IDENTITY=1
mode=decoder
export GROUP_FILTERS=1 GROUP_TAP=after GROUP_DECODER=1
export TASK_SCALARS=1 TASK_ENV_READ=1
export OPEN_NORMAL=1
export DEFAULT_STORAGE=1
export OMITTED=1
export RECORD_SLICE=tail
export TUPLE_BOUND=1
export FRESH_TUPLE=1
export SINGLETON_PROJECTION=1
export SINGLETON_CTOR=1
export CONSTRUCTOR_BRANCHES=1
export ENQUEUE_EXIT=1
export RESCUE_NORMAL=after RESCUE_FORWARD=1
export REUSE_JOBS=1
export HOLD_NARROW=1 NORMAL_JOBS=1
export NORMAL_STORAGE=1 MERGE_REST=1 REST_PERSISTED=1 SAVED_DELIVERY=1 SAVED_ASSOCIATION=1 REST_SLOTS=1 REST_MODELS=1 GUARDED_SAVE=1 REST_CLOSURE=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
done
ruby "$dir/delivery_audit.rb" "$out" after $mode "$out/$mode-audit.json"
finals=()
for checker in scarp steep;do
  prior=$(find "$out/$checker-after" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-$mode" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  finals+=("$final")
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-$mode-pos.json"
  bundle exec ruby "$dir/nested_delta.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-$mode-nested.json"
  bundle exec ruby -Ilib "$dir/group_decoder_test.rb" "$root" "$final/report.json"
done
cmp "$out/scarp-$mode-pos.json" "$out/steep-$mode-pos.json"
cmp "$out/scarp-$mode-nested.json" "$out/steep-$mode-nested.json"
