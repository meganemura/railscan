#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,$d' "$here/Ingress.lean" >IngressCore.lean
 lean -o IngressCore.olean IngressCore.lean
 sed '/^def main/,$d' "$here/ReRead.lean" >ReadCore.lean
 lean -o ReadCore.olean ReadCore.lean
)
ruby "$here/lookup_guard.rb" "$2" "$3" "$4" "$5"
