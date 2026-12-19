#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
export LEAN_PATH=$1
mkdir "$LEAN_PATH"
app=verification/targets/lobsters
rbs=$2
tap=$3
for m in LoopExit RetryExit TraceEvidence; do
  lean -o "$LEAN_PATH/$m.olean" "$d/$m.lean"
done
ruby "$d/drain_read.rb" "$LEAN_PATH"
ruby "$d/retry_exit.rb" "$app" "$rbs"
lean --run "$d/RetryRead.lean" "$rbs" "$app"/app/models/{invitation,invitation_request}.rb
lean "$d/UntilId.lean"
ruby "$d/until_id.rb" "$app" "$rbs"
ruby -I"$tap" "$d/time_readings.rb"
ruby -I"$tap" "$d/time_site.rb" "$app"
sed '/^def main/,$d' "$d/TimeSite.lean" >"$LEAN_PATH/TimeSite.lean"
lean -o "$LEAN_PATH/TimeSite.olean" "$LEAN_PATH/TimeSite.lean"
ruby "$d/time_consensus.rb" "$app" "$LEAN_PATH"
ruby "$d/array_choice.rb" "$app" "$LEAN_PATH"
sed '/^def main/,/^namespace ArrayChoice/{ /^namespace ArrayChoice/!d; }' "$d/ArrayChoice.lean" >"$LEAN_PATH/ArrayChoice.lean"
lean -o "$LEAN_PATH/ArrayChoice.olean" "$LEAN_PATH/ArrayChoice.lean"
ruby "$d/page_choice.rb" "$app" "$rbs"
sha256sum "$LEAN_PATH"/{candidate.rbs,rows.json,array-sites.json}
