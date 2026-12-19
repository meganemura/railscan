#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
bash "$d/loop_release.sh" "$o"
export LEAN_PATH="$PWD/$o"
ruby "$d/loop_family.rb" "$o"
sed '/^def main /,$d' "$d/LoopRelease.lean" >"$o/LoopRelease.lean"
(cd "$o"; lean -o LoopRelease.olean LoopRelease.lean)
lean --run "$d/LoopFamily.lean" "$o"
sha256sum "$o"/{extend,singleton}.json
