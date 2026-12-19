#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1/reads
export LEAN_PATH="$o:$1"
sed '/^def main /,$d' "$d/VoteWrites.lean" >"$o/VoteWrites.lean"
lean -o "$o/VoteWrites.olean" "$o/VoteWrites.lean"
lean --run "$d/CountOnly.lean" "$o/next.rbs"
ruby "$d/count_only.rb" "$o"
rbs -I "$o/next.rbs" validate
sha256sum "$o/next.rbs"
