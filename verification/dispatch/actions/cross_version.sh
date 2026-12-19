#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
export SCARP_RBS_DIR=$(bundle show rbs)
for id in 17156741181 17152387650; do
  for mode in core all; do
    run=tmp/$id-$mode-checked
    ruby "$d/transfer.rb" tmp/e3lobsters tmp/saved/17156741181 tmp/saved/$id "$mode"
    bash "$d/offline.sh" verification/targets/lobsters tmp/saved/$id tmp/e3lobsters/$id-$mode "$run"
    ruby "$d/offline_diff.rb" "$run"
  done
done
for mode in core all; do
  cmp tmp/e3lobsters/17156741181-$mode.json tmp/e3lobsters/17152387650-$mode.json
done
