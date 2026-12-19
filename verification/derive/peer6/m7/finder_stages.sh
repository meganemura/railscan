#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
lean --run "$d/StoryFinder.lean" "$o"
sed '/^def main /,$d' "$d/StoryFinder.lean" >"$o/StoryFinder.lean"
(cd "$o"; lean -o StoryFinder.olean StoryFinder.lean)
LEAN_PATH="$o" lean --run "$d/FinderStages.lean" "$o"
ruby "$d/finder_stages.rb" "$o"
