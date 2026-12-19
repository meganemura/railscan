#!/usr/bin/env bash
# Reuse a completed model-cycle replay, including its checked baseline.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
export PARAM_COUNTS=1
export COUNT_BOOT="$out/boot.json"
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
export PARENT_CONTEXT=1 MODEL_CYCLE=1 RELATION_EXIT=1
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-exit" >"$out/$checker-exit.log"
done
ruby "$dir/delivery_audit.rb" "$out" checked exit "$out/exit-audit.json"
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-checked/1/sig" "$out/$checker-exit/2/sig" >"$out/$checker-exit-pos.json"
  bundle exec ruby -Ilib "$dir/relation_exit_test.rb" "$root" "$out/$checker-exit/2/report.json"
done
cmp "$out/scarp-exit-pos.json" "$out/steep-exit-pos.json"
