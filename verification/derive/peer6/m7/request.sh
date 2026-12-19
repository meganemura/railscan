#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,$d' "$here/ParamsFlow.lean" >ParamsCore.lean
 lean -o ParamsCore.olean ParamsCore.lean
)
ruby "$here/request.rb" "$2" "$3" "$4"
