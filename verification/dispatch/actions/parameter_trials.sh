#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
app=$1 saved=$2 restored=$3 combined=$4 out=$5
mkdir "$out"
export CHECK_ALL_APP=1
ruby "$d/parameter_replay.rb" "$restored" "$combined" "$out/joint" 1 2 3 4 5
INCLUDE_RETURNS=1 ruby "$d/parameter_replay.rb" "$out/joint" "$combined" "$out/cache" 1 2
for variant in joint cache; do
  prefix="$out/$variant"
  bash "$d/offline.sh" "$app" "$saved" "$prefix" "$prefix-checked"
  ruby "$d/offline_diff.rb" "$prefix-checked"
done
for id in 0 1 2 3 4 5; do
  prefix="$out/arg$id"
  ruby "$d/parameter_replay.rb" "$restored" "$combined" "$prefix" "$id"
  bash "$d/offline.sh" "$app" "$saved" "$prefix" "$prefix-checked"
  if [[ $id == 0 ]]; then
    ruby -rjson -e '
      before, after = ARGV.map do |path|
        JSON.parse(File.read(path)).fetch("files").flat_map do |f|
          Array(f["calls"]).map { |c| [[f["path"],c["start"],c["method_name"]],c["return_type"]] }
        end.to_h
      end
      drift = before.select { |key,t| t != "untyped" && after[key] != t }
      raise unless drift.size == 1 && drift.keys.first.last == "each"
      p drift
    ' "$prefix-checked"/{before,after}.json
  else
    ruby "$d/offline_diff.rb" "$prefix-checked"
  fi
done
