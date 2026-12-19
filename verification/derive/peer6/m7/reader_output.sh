#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/reader_decode.rb" "$o"
sed '/^def main /,$d' "$d/ValueCoverage.lean" >"$o/ValueCoverage.lean"
(cd "$o"; lean -o ValueCoverage.olean ValueCoverage.lean)
lean --run "$d/ReaderOutput.lean" "$o"
