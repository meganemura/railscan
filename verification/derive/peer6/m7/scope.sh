#!/usr/bin/env bash
set -euo pipefail
# output.sh build directory, Writebook, peer rows, nullable slots, fresh directory
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
mkdir "$5"
ruby "$here/correlated.rb" "$2" "$3" "$4" "$5/pair"
(
  cd "$1"
  sed '/^def main/,$d' "$here/Correlated.lean" >CorrelatedCore.lean
  lean -o CorrelatedCore.olean CorrelatedCore.lean
)
ruby "$here/scope_calls.rb" "$2" "$3" "$5/pair" "$5/calls"
ruby "$here/scope_revoke.rb" "$4" "$5"
