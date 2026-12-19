#!/usr/bin/env bash
# Reuse the exact boot and sources. Audit diagnostics including the upstream
# introduction of nullable storage, not just the marginal reader rule.
set -eu
dir=$(dirname "$(realpath "$0")")
out=$(realpath "$1")
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1 PARAM_COUNTS=1 CTOR_HOSTS="$out/hosts.json"
source <(sed -n '/^source /,/^for checker/{ /^for checker/d;p; }' "$dir/replay_envread.sh")
export GROUP_TAP=after GROUP_FILTERS=1 GROUP_DECODER=1 GROUP_LOOKUP=after
export GROUP_STORAGE=before GROUP_FACTORY=before GROUP_READ=before
for checker in scarp steep;do
  bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-control" >"$out/$checker-control.log"
done
ruby "$dir/delivery_audit.rb" "$out" control after "$out/control-audit.json"
