#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
base=$1 out=$2
args=()
while IFS= read -r lib; do args+=(-r "$lib"); done < "$base/libs"
[[ ${#args[@]} == 102 ]]
rbs "${args[@]}" -I "$out/sig" validate
ruby "$d/effective.rb" "$out" "$out/effective" $(cat "$base/libs")
cmp "$out/effective/effective.json" "$base/cache/effective/effective.json"
