#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
out=$1
sed '/^def main /,$d' "$d/LobsterLoop.lean" >"$out/LobsterLoop.lean"
cp "$d/VoteState.lean" "$out/"
(cd "$out";export LEAN_PATH=.;lean -o LobsterLoop.olean LobsterLoop.lean;lean -o VoteState.olean VoteState.lean)
LEAN_PATH="$out" ruby "$d/vote_batch.rb" "$out"
sha256sum "$out"/{inventory,checked}.json
