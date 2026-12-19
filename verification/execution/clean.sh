#!/bin/bash
set -euo pipefail
# First run the peer checker. Its fresh output pins the same Body and Terminal.
export LEAN_PATH=$(realpath "$1")
peer=$(realpath "$2")
frontier=$(realpath "$3")
cd "$(dirname "$0")"
echo "7772c09a5e0a1f8d117dac64d96edb5fe4e3640035eec2c01a012e2a6b94730c  $peer" | sha256sum -c -
for file in Body SourceExits Terminal; do cmp "$file.lean" "$LEAN_PATH/$file.lean"; done
sed '/^def main/,$d' "$peer" > "$LEAN_PATH/PeerSend.lean"
(cd "$LEAN_PATH"; lean -o PeerSend.olean PeerSend.lean)
lean -DmaxHeartbeats=1800000 -o "$LEAN_PATH/Clean.olean" Clean.lean
lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/More.olean" More.lean
lean --run CheckedSend.lean "$LEAN_PATH/term.json" | tee "$LEAN_PATH/clean.log"
ruby classify.rb "$LEAN_PATH" "$frontier"
