#!/usr/bin/env bash
set -euo pipefail
m=$(dirname "$0")
s=$(realpath "${1:?generated clean shop}")
out=$(realpath -m "${2:?fresh output}")
mkdir "$out"
ruby "$m/generate.rb" "$s" "$out" ${INPUTS:+"$INPUTS"}
lean --run "$m/Plan.lean" "$out/plan.json" > "$out/results.json"
ruby "$m/write.rb" "$s" "$out" "$out"
ruby "$m/report.rb" "$out"
