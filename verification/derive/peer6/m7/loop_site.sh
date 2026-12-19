#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/loop_family.sh" "$o"
export LEAN_PATH="$PWD/$o"
sed '/^def main /,$d' "$d/LoopFamily.lean" >"$o/LoopFamily.lean"
(cd "$o"; lean -o LoopFamily.olean LoopFamily.lean)
ruby "$d/loop_site.rb" "$o"
lean --run "$d/LoopSite.lean" "$o"
ruby "$d/loop_site.rb" "$o" read
sha256sum "$o"/{sites.json,extend.tsv,singleton.tsv}
