#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=tmp/r91
app=verification/targets/lobsters
base="$r/traffic3/full.rbs"
out=$1
mkdir "$out"
export LEAN_PATH="$out:$r/breaksuite1"
export GEM_PATH="$PWD/$r/kwtools:$(gem env gempath)" PATH="$PWD/$r/kwtools/bin:$PATH"
for m in BreakJoin BreakPaths PathSummary TopicTake StoryFinder FinderStages FinderPair; do
  sed '/^def main /,$d' "$d/$m.lean" >"$out/$m.lean"
  lean -o "$out/$m.olean" "$out/$m.lean"
done
ruby "$d/path_summary.rb" "$out"
ruby "$d/guarded_write.rb" "$out/guards"
ruby "$d/topic_consumer.rb" "$app" "$base" "$out"
ruby "$d/topic_route.rb" "$app" "$base" "$out"
lean "$d/FinderRoute.lean"
ruby "$d/finder_request.rb" "$app" "$base" "$out"
sha256sum "$out"/{probe.rbs,guards/probe.rbs,routes.json,wide.rbs,requests.json}
