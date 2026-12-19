#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
out=$1
base=$2
mkdir "$out"
r=$PWD/tmp/r91
export GEM_PATH="$r/kwtools:$(gem env gempath)" PATH="$r/kwtools/bin:$PATH"
sed '/^def main /,$d' "$d/VoteDispatch.lean" >"$out/VoteDispatch.lean"
lean -o "$out/VoteDispatch.olean" "$out/VoteDispatch.lean"
ruby "$d/vote_dispatch.rb" verification/targets/lobsters "$base" "$out"
ruby "$d/vote_body.rb" verification/targets/lobsters "$base" "$out"
ruby "$d/vote_readback.rb" "$out"
sha256sum "$out"/{candidate.rbs,bodies.json,readback.json}
