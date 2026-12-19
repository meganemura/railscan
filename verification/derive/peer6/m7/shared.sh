#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
(
 cd "$1"
 sed '/^def main/,/^namespace Metadata/{ /^namespace Metadata/!d; }' "$here/LookupGuard.lean" >LookupCore.lean
 lean -o LookupCore.olean LookupCore.lean
 lean "$here/Shared.lean"
)
ruby "$here/shared.rb" "${@:2}"
