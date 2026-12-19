#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,$d' "$here/SourceRule.lean" >SourceCore.lean
 lean -o SourceCore.olean SourceCore.lean
)
ruby "$here/verified_send.rb" "${@:2}"
