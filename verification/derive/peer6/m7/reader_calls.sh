#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/reader_calls.rb" verification/targets/lobsters "$o"
for mode in calls no_calls; do
  lean --run "$d/LbReaders.lean" "$o/$mode.json" "$o/slots.json" "$o/$mode.rbs" normal closed
done
cmp "$o/no_calls.rbs" "$o/path-none.rbs"
ruby -r"./$d/reader_paths_read.rb" -e '
dir=ARGV.first
expect=members("#{dir}/path-none.rbs").merge(
  %w[::Comment current_reply]=>"() -> (bool | ::Hash[::Integer | nil, bool] | nil)",
  %w[::Comment vote_summary]=>"() -> (::Array[::Vote] | nil)",
  %w[::Story new_user_acculturation_error]=>"() -> (::ModMail | nil)")
got=members("#{dir}/calls.rbs")
raise (got.to_a-expect.to_a).inspect unless got==expect
p got.size' "$o"
lean --run "$d/PathSemantics.lean" "$o/calls.json" "$o/slots.json" |tee "$o/semantic_calls.log"
test "$(grep -c '^::' "$o/semantic_calls.log")" = 13
