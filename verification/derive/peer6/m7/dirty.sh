#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
lean "$d/LoopInput.lean"
ruby "$d/job.rb" "$o"
lean --run "$d/Dirty.lean" "$o"
sed '/^def main /,$d' "$d/Dirty.lean" >"$o/Dirty.lean"
(cd "$o";lean -o Dirty.olean Dirty.lean)
LEAN_PATH="$o" lean --run "$d/Job.lean" "$o"
ruby "$d/dirty_read.rb" "$o"
rbs -I "$o/tracked.rbs" validate
sha256sum "$o"/{dirty.json,tracked.rbs}
rbs -I "$o/scheduled.rbs" validate
sha256sum "$o"/{jobs.json,scheduled.rbs}
