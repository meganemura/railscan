#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
base=$1
out=$2
app=verification/targets/lobsters
bash "$d/vote_dispatch.sh" "$out" "$base/wide.rbs"
export LEAN_PATH="$out:$base"
lean -o "$out/FinderRoute.olean" "$d/FinderRoute.lean"
ruby "$d/finder_keys.rb" "$app" "$out"
ruby "$d/finder_key_calls.rb" "$app" tmp/r91/traffic3/full.rbs "$out"
for m in VoteReadback VoteSite;do
  sed '/^def main /,/^namespace VoteSite/{ /^namespace VoteSite/!d; }' "$d/$m.lean" >"$out/$m.lean"
  lean -o "$out/$m.olean" "$out/$m.lean"
done
ruby "$d/vote_site.rb" "$app" "$out" "$out"
sha256sum "$out"/{candidate.rbs,routes.json,replay.json,site-results.json,stage-results.json}
for m in VoteStages VoteReason; do
  sed '/^def main /,$d' "$d/$m.lean" >"$out/$m.lean"
  lean -o "$out/$m.olean" "$out/$m.lean"
done
lean "$d/VoteFlag.lean"
ruby "$d/vote_reason.rb" "$app" "$out"
lean "$d/VoteTail.lean"
ruby "$d/vote_tail.rb" "$app" "$out"
ruby "$d/vote_guard.rb" "$app" "$out"
