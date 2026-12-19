#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
mkdir "$3"
export LEAN_PATH=$(realpath "$3")
(
 cd "$3"
 sed '/^def main/,$d' "$here/Ingress.lean" >IngressCore.lean
 lean -o IngressCore.olean IngressCore.lean
)
ruby "$here/request_value.rb" "$@"
