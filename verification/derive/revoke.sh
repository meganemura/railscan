#!/usr/bin/env bash
set -euo pipefail
m=$(dirname "$0")
s=$(realpath "${1:?clean shop}")
prior=$(realpath "${2:?previous run}")
out=$(realpath -m "${3:?fresh directory}")
shift 3
mkdir "$out"
ruby "$m/generate.rb" "$s" "$out" ${INPUTS:+"$INPUTS"}
cmp "$prior/plan.json" "$out/plan.json"
cmp "$prior/before.json" "$out/before.json"
lean --run "$m/Plan.lean" "$out/plan.json" "$@" >"$out/results.json"
ruby "$m/write.rb" "$s" "$out" "$out"
ruby "$m/report.rb" "$out"
