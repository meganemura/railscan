#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
export SCARP_RBS_DIR=$(bundle show rbs)
for pair in codetriage:17149224389 lobsters:17156741181; do
  t=${pair%:*}
  id=${pair#*:}
  saved=tmp/saved/$id
  out=tmp/e3$t
  app=verification/targets/$t
  prefix=$out/$id-full
  bundle exec ruby "$d/permission.rb" "$out" "$saved" tmp/$t-offline
  bundle exec ruby "$d/keys.rb" "$app" "$out" "$saved" tmp/$t-offline
  ruby "$d/guard_keys.rb" "$prefix"
  for mode in permission guarded; do
    run=tmp/$t-$mode
    if [[ $mode == guarded ]]; then run=$run-checked; fi
    bash "$d/offline.sh" "$app" "$saved" "$prefix-$mode" "$run"
    ruby "$d/offline_diff.rb" "$run"
    bundle exec ruby "$d/raw_probe.rb" "$prefix-permission.json" tmp/$t-offline "$run"
    bundle exec ruby -Ilib "$d/permission_steep.rb" "$run" "$saved"
  done
done
