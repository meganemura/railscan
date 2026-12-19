#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
lean -o "$o/NormalUnion.olean" "$d/NormalUnion.lean"
sed '/^def main /,$d' "$d/CacheCut.lean" >"$o/CacheCut.lean"
(cd "$o"; lean -o CacheCut.olean CacheCut.lean)
lean --run "$d/CacheEvidence.lean" "$o"
sed '/^def main /,$d' "$d/CacheEvidence.lean" >"$o/CacheEvidence.lean"
(cd "$o"; lean -o CacheEvidence.olean CacheEvidence.lean)
lean -o "$o/CacheSequence.olean" "$d/CacheSequence.lean"
lean -o "$o/CacheNested.olean" "$d/CacheNested.lean"
lean --run "$d/CacheGate.lean" "$o"
ruby "$d/cache_nested.rb"
