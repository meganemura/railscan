#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
facts=$1 base=$2 out=$3
ruby "$d/record_origins.rb" "$facts" "$base" "$out"
args=()
while IFS= read -r lib; do args+=(-r "$lib"); done < "$base/libs"
[[ ${#args[@]} == 102 ]]
rbs "${args[@]}" -I "$out/sig" validate
ruby "$d/effective.rb" "$out" "$out/effective" $(cat "$base/libs")
cmp "$out/effective/effective.json" "$base/cache/effective/effective.json"
ruby "$d/record_read.rb" "$base" "$out"
ruby "$d/record_domain.rb" "$base/cache" "$out"
lean --run "$d/RecordOrigins.lean" "$out/joined.json" "$out/domain.json"
sha256sum "$out/joined.json" "$out/domain.json"
