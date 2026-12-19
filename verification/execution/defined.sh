#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
build=$(mktemp -d)
export LEAN_PATH="$build"
for mod in SourceExits Body Translation DefinedField; do
  lean -DmaxHeartbeats=3000000 -o "$build/$mod.olean" "$mod.lean"
done
ruby compare.rb
rows=()
for root in "$@"; do
  out="$build/root${#rows[@]}"
  ruby lower.rb "$root" "$out" > "$out.log"
  ruby audit.rb "$root" "$out" | tail -1
  ruby symbolic.rb "$out/rows.json"
  rows+=("$out/rows.json")
done
ruby defined_test.rb "${rows[@]}"
echo "Build and audit records: $build"
