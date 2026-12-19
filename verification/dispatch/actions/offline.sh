#!/usr/bin/env bash
set -euo pipefail
app=$1
saved=$2
overlay=$3
out=$4
mkdir -p "$out"
dir=$(mktemp -d "$out/check.XXXXXX")
mkdir -p "$dir/app"
scope=app/controllers
if [[ ${CHECK_ALL_APP:-0} == 1 ]]; then scope=app; fi
cp -r "$app/$scope/." "$dir/$scope/"
cp -r "$saved/full/sig" "$dir/"
printf 'target :probe do\n  signature "sig"\n  check "%s"\nend\n' "$scope" > "$dir/Steepfile"
ruby -rjson -e 'p = ARGV.first; libs=JSON.parse(File.read(ARGV.last)).fetch("libraries").fetch("loaded"); File.write(p,File.read(p).sub("  signature", "  library "+libs.map(&:inspect).join(", ")+"\n  signature"))' "$dir/Steepfile" "$saved/full/facts.json"
for view in before after; do
  if [[ $view == after ]]; then cp -r "$overlay/." "$dir/sig/sigfactory/"; fi
  status=0
  (cd "$dir"; "$SCARP_EXECUTABLE" check --format=json --calls --results --output="$view.json") || status=$?
  test "$status" -le 1
  cp "$dir/$view.json" "$out/"
done
