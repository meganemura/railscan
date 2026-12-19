#!/usr/bin/env bash
# Reuse guard-dispatch fixture and its unchanged fixed baseline
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1 PARAM_COUNTS=1 COUNT_BOOT="$out/boot.json"
export COUNT_SCOPES=1
export COUNT_BRANCHES=1
export QUERY_EFFECTS=1
export COUNT_REGION=1
export COUNT_TOTAL=1
export COUNT_LAZY=1
export COUNT_ARITHMETIC=1
export COUNT_FAMILY=1
export COUNT_INTERSECTION=1
export CONTEXT_INPUT=1 CALLBACK_CONTEXT=1 CONCERN_CONTEXT=1
export PARENT_CONTEXT=1 MODEL_CYCLE=1 RELATION_EXIT=1 PREVIEW_RELATION=1
export YIELD_CYCLE=1 YIELD_RETURNS=1 CLASS_INPUTS=1 DELIVERY_SELF=1 CLASS_JOB=1 DISJOINT_INPUTS=1
export GUARD_DISPATCH=1 JOINT_DELIVERY=1 JOB_FORWARD=1 JOB_PREFIX=prefix JOB_EXIT=graph JOB_EMPTY=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-joint" >"$out/$checker-joint.log"
done
ruby "$dir/delivery_audit.rb" "$out" fixed joint "$out/joint-audit.json"
for checker in scarp steep;do
  final=$(find "$out/$checker-joint" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-fixed/1/sig" "$final/sig" >"$out/$checker-joint-pos.json"
  bundle exec ruby "$dir/slot_roots.rb" "$root" "$final" "$out/$checker-joint-roots.json"
done
cmp "$out/scarp-joint-pos.json" "$out/steep-joint-pos.json"
