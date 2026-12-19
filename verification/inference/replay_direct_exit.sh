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
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-direct" >"$out/$checker-direct.log"
done
ruby "$dir/delivery_audit.rb" "$out" exit direct "$out/direct-audit.json"
