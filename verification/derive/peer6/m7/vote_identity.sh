#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/vote_identity.rb" verification/targets/lobsters tmp/r74/fix/actual.json "$o/loops.json" "$o/identity.json"
sed '/^def main /,$d' "$d/VoteBatch.lean" > "$o/VoteBatch.lean"
(cd "$o"; LEAN_PATH=. lean -o VoteBatch.olean VoteBatch.lean)
LEAN_PATH="$o" lean --run "$d/VoteIdentity.lean" "$o/identity.json"
sha256sum "$o/identity.json"
