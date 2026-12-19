#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=$1
pairs=$2
out=$3
ruby "$d/kw_branch.rb" "$r/reqall2/merge" "$r/targs5/ledger.json" "$out" "$r/routev2/sig/_external_names.rbs" split
sed '/^def main /,$d' "$d/KwBranch.lean" >"$out/KwBranch.lean"
(cd "$out";lean -o KwBranch.olean KwBranch.lean)
LEAN_PATH="$out" lean --run "$d/KwFrame.lean" "$out/kw.json"
bash "$d/route_validate.sh" "$r/envelope1" "$out"
ruby "$d/kw_consumers.rb" "$pairs" "$out/probe" "$out"
sha256sum "$out"/{kw,certificate,probe/compare}.json
