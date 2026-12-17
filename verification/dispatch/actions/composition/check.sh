#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
root=$1
work=$2
mkdir "$work"
for mode in off conditional callback cache callback,cache permission; do
  if [[ $mode == off ]]; then
    ruby "$d/apply.rb" "$root" "$work/$mode" off
    diff -qr "$root/sig" "$work/$mode/sig"
  else
    REVOKE=${mode#conditional} ruby "$d/apply.rb" "$root" "$work/$mode" conditional
  fi
done
ruby -rjson -e '
  applied=->(mode){ JSON.parse(File.read("#{ARGV[0]}/#{mode}/dispatch.json"))["rows"].select { %w[added refined].include?(_1["status"]) }.map { _1.values_at("path","sha","owner","kind","byte","name") } }
  raise unless (applied.call("callback") & applied.call("cache"))==applied.call("callback,cache")
' "$work"
