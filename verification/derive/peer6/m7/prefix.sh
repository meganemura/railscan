#!/usr/bin/env bash
# Run on the pinned store.sh output directory
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
cd "$1"
sed '/^def main/,$d' "$here/Choice.lean" >ChoiceCore.lean
lean -o ChoiceCore.olean ChoiceCore.lean
for f in lb writes; do
  lean -DmaxHeartbeats=1600000 --run "$here/Prefix.lean" "$f.json" | tee "$f.prefix"
done
test "$(tail -1 lb.prefix)" = '[4,87,234,347,350,351,482,548,551,553,595,597,613,614,691,839,841,846,855,933,948]'
test "$(tail -1 writes.prefix)" = '[12,14,15,16,17,43,507,524,601,640,641,756,835,878,881,923,924]'
sed '/^def main/,$d' "$here/Prefix.lean" >PrefixCore.lean
lean -DmaxHeartbeats=1600000 -o PrefixCore.olean PrefixCore.lean
lean -DmaxHeartbeats=3000000 --run "$here/Negotiation.lean" writes.json | tee writes.neg
test "$(tail -1 writes.neg)" = '[13,194,196,199,205,209,212,415,417,425,844,929,934,940]'
