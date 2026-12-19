#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
export SCARP_RBS_DIR=$(bundle show rbs)
work=$1
app=verification/targets/lobsters
for id in 17152387650 17156741181; do
  saved=tmp/saved/$id
  prefix=tmp/e3lobsters/$id-full
  dest=$work/$id-pages
  for mode in NO_HITS full; do
    env "$mode=1" bundle exec ruby "$d/page_paths.rb" "$app" "$prefix" "$saved" "$work/$id-full" "$dest-$mode"
    PAGE_AUDIT=1 bundle exec ruby "$d/return_ledger.rb" "$app" "$prefix" "$saved" "$dest-$mode"
  done
  bash "$d/offline.sh" "$app" "$saved" "$dest-full" "$dest-run"
  ruby "$d/offline_diff.rb" "$dest-run"
  ruby "$d/page_audit.rb" "$dest-run" "$dest-full"
done
