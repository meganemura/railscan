#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,$d' "$here/ScopedTxn.lean" >ScopedCore.lean
 lean -o ScopedCore.olean ScopedCore.lean
)
ruby "$here/commit.rb" "$2" "$3" "$4" "$5"
