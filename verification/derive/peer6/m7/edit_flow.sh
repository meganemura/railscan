#!/usr/bin/env bash
# paired.sh build directory, Writebook, peer rows, book/all.tsv, fresh output
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
  cd "$1"
  sed '/^def main/,$d' "$here/EditTxn.lean" >EditCore.lean
  lean -o EditCore.olean EditCore.lean
)
ruby "$here/edit_flow.rb" "$2" "$3" "$4" "$5"
