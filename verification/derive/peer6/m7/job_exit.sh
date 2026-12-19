#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
out=$1
mkdir "$out"
export LEAN_PATH="$PWD/$out"
cp "$d/RestFrame.lean" "$out"
sed '/^open JobExit/,$d' "$d/JobExit.lean" >"$out/JobExit.lean"
(cd "$out"; lean -o RestFrame.olean RestFrame.lean; lean -o JobExit.olean JobExit.lean)
sed '/^structure Entry/,$d' "$d/JobState.lean" >"$out/JobState.lean"
(cd "$out"; lean -o JobState.olean JobState.lean)
cp "$d/JobCleanup.lean" "$out"
(cd "$out"; lean -o JobCleanup.olean JobCleanup.lean)
lean "$d/JobMachine.lean"
ruby "$d/job_exit.rb" verification/targets/lobsters "$out"
ruby "$d/job_ripper.rb" verification/targets/lobsters "$out"
lean --run "$d/JobLower.lean" "$out/ripper.json" "$out/plans.json"
sed '/^def main/,$d' "$d/JobLower.lean" >"$out/JobLower.lean"
(cd "$out"; lean -o JobLower.olean JobLower.lean)
lean --run "$d/JobPolarity.lean" "$out/ripper.json" "$out/control.json"
lean --run "$d/JobState.lean" "$out/plans.json"
ruby "$d/job_read.rb" "$out" tmp/r74/fix/actual.json
sha256sum "$out/plans.json" "$out/trial0.rbs"
lean --run "$d/JobDecode.lean" "$out/ripper.json" "$out/plans.json" "$out/trial0.rbs"
