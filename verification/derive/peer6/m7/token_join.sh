#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,$d' "$here/Commit.lean" >CommitCore.lean
 lean -DmaxHeartbeats=2500000 -o CommitCore.olean CommitCore.lean
 lean "$here/TokenJoin.lean"
)
ruby "$here/token_join.rb" "$2" "$3" "$4" "$5"
