#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
export SCARP_RBS_DIR=$(bundle show rbs)
app=verification/targets/lobsters
out=tmp/e3lobsters
work=$(mktemp -d tmp/after.XXXXXX)
echo "$work"
for id in 17152387650 17156741181; do
  saved=tmp/saved/$id
  ruby "$d/transfer.rb" "$out" tmp/saved/17156741181 "$saved" all
  for mode in NO_AUTH NO_AFTER full; do
    env "$mode=1" bundle exec ruby "$d/after_paths.rb" "$app" "$out/$id-full" "$saved" "$work/$id-$mode" "$out/$id-all"
  done
  run=$work/$id-checked
  bash "$d/offline.sh" "$app" "$saved" "$work/$id-full" "$run"
  ruby "$d/offline_diff.rb" "$run"
done
ruby -rjson -e '
  %w[NO_AUTH NO_AFTER full].zip([1,2,4]).each do |mode,n|
    rows=Dir.glob("#{ARGV.first}/*-#{mode}.json").map { JSON.parse(File.read(_1))["evidence"] }
    raise unless rows.size==2 && rows.uniq.size==1 && rows.first.size==n
  end' "$work"
