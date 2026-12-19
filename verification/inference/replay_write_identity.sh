#!/usr/bin/env bash
# Independent method-only experiment on the same fixture.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1 PARAM_COUNTS=1 CTOR_HOSTS="$out/hosts.json"
source <(sed -n '/^source /,/^for checker/{ /^for checker/d;p; }' "$dir/replay_envread.sh")
export GROUP_TAP=after GROUP_FILTERS=1 GROUP_DECODER=1 GROUP_LOOKUP=after
export GROUP_STORAGE=before GROUP_FACTORY=before GROUP_READ=before
export GROUP_PROJECTION=after GROUP_JOIN=after ASSIGNMENT_EXIT=after DIRECT_EXIT=after
export CHAIN_EXIT=after NORMAL_SCC=after WRITE_IDENTITY=after IDENTITY_BOUND=0 IDENTITY_NULLABLE=0
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-poly" >"$out/$checker-poly.log"
done
ruby "$dir/delivery_audit.rb" "$out" after poly "$out/poly-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-after" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-poly" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-poly-pos.json"
done
cmp "$out/scarp-poly-pos.json" "$out/steep-poly-pos.json"
bundle exec ruby -Ilib "$dir/write_identity_test.rb" "$out"
