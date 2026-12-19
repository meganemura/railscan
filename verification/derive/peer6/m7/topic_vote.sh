#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
cp "$d/SearchYield.lean" "$o"
sed '/^def main /,$d' "$d/AttributeReader.lean" >"$o/AttributeReader.lean"
(cd "$o"; lean -o SearchYield.olean SearchYield.lean; lean -o AttributeReader.olean AttributeReader.lean)
lean "$d/TopicVote.lean"
ruby "$d/topic_vote.rb" "$o"
