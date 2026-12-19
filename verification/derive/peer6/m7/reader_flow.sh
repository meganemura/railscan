#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/reader_flow.rb" verification/targets/lobsters "$o"
for mode in flow flow_cut; do
  lean --run "$d/LbReaders.lean" "$o/$mode.json" "$o/slots.json" "$o/$mode.rbs" normal closed
done
ruby -r"./$d/lb_setter_read.rb" -e '
dir=ARGV.first
expect=members("#{dir}/calls.rbs").merge(
  %w[::Comment current_vote]=>"() -> ({ vote: ::Integer } | { vote: ::Integer, reason: ::String } | nil | ::Vote)",
  %w[::Story topic_change_action]=>"() -> (::String | nil)")
raise unless expect.size==29 && members("#{dir}/flow.rbs")==expect
cut=expect.reject{|(o,k),_|o=="::Comment" && %w[current_vote current_reply vote_summary].include?(k)}
raise unless cut.size==26 && members("#{dir}/flow_cut.rbs")==cut' "$o"
lean --run "$d/PathSemantics.lean" "$o/flow.json" "$o/slots.json" |tee "$o/semantic_flow.log"
test "$(grep -c '^::' "$o/semantic_flow.log")" = 15
