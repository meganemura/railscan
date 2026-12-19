#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
export SCARP_RBS_DIR=$(bundle show rbs)
p=tmp/e3codetriage/17149224389-full
saved=tmp/saved/17149224389
app=verification/targets/codetriage
work=$(mktemp -d tmp/cachepaths.XXXXXX)
echo "$work"
for mode in NO_CACHE full; do
  env "$mode=1" bundle exec ruby "$d/cache_paths.rb" "$app" "$p" "$saved" "$work/$mode"
  bundle exec ruby "$d/return_ledger.rb" "$app" "$p" "$saved" "$work/$mode"
done
ruby -rjson -e 'JSON.parse(File.read(ARGV[0]))["changes"].each { |c| puts c["deps"]["key"] if c["deps"]["key"] }' "$work/full.json" |
while IFS= read -r key; do
  dest=$work/$(printf %s "$key" | sha256sum | cut -c1-16)
  REVOKE="$key" bundle exec ruby "$d/cache_paths.rb" "$app" "$p" "$saved" "$dest"
  ruby -rjson -e 'full,subset=ARGV.take(2).map { JSON.parse(File.read(_1))["changes"] }; raise unless subset==full.reject { _1["deps"]["key"]==ARGV.last }' "$work/full.json" "$dest.json" "$key"
done
run=$work/full-checked
bash "$d/offline.sh" "$app" "$saved" "$work/full" "$run"
ruby "$d/offline_diff.rb" "$run"
bundle exec ruby "$d/raw_probe.rb" "$p-permission.json" tmp/codetriage-offline "$run"
bundle exec ruby -Ilib "$d/permission_steep.rb" "$run" "$saved"
