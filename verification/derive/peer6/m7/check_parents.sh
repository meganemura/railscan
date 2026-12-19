#!/usr/bin/env bash
set -euo pipefail
r=$1
out=$2
d=$(dirname "$0")
ruby "$d/check_parents.rb" "$out"
lean --run "$d/ExternalParents.lean" "$out/parents.json"
rbs -r logger -r forwardable -r tempfile -r erb -r json -r net-http -r timeout -r uri -r socket -r openssl -I "$out/wrong" -I "$r/sends1/cache/sig" validate
