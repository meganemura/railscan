#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
export LEAN_PATH=$(realpath "$1")
dir=$(realpath "$2")
cd "$1"
for f in Scalar Nullable; do
  sed '/^def main/,$d' "$here/$f.lean" >"${f}Core.lean"
  lean -o "${f}Core.olean" "${f}Core.lean"
done
lean --run "$here/Output.lean" "$dir"
lean --run "$here/Output.lean" "$dir/hold"
