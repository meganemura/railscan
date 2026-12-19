#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o"
for m in TrafficRange TrafficLocals TrafficFlow;do
  sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
  (cd "$o";LEAN_PATH=. lean -o "$m.olean" "$m.lean")
done
LEAN_PATH="$o" ruby "$d/traffic_flow.rb" verification/targets/lobsters tmp/r74/fix "$o" tmp/r91/loop4/full_nullable.rbs
sha256sum "$o"/{flow,cache,cache_results}.json
