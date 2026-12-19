#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=$1
out=$2
ruby "$d/kw_branch.rb" "$r/reqall2/merge" "$r/targs5/ledger.json" "$out" "$r/routev2/sig/_external_names.rbs"
lean --run "$d/KwBranch.lean" "$out/kw.json"
bash "$d/route_validate.sh" "$r/envelope1" "$out"
sha256sum "$out"/{kw,certificate}.json
