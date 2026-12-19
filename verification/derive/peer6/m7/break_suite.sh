#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$2
bash "$d/each_cleanup.sh" "$1" "$o"
export LEAN_PATH="$o"
for m in LobsterLoop EachFirst BreakUse;do
  sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
  lean -o "$o/$m.olean" "$o/$m.lean"
done
lean "$d/EachLobster.lean"
ruby "$d/each_first.rb" "$o"
ruby "$d/bare_effect.rb" verification/targets/lobsters tmp/r74/fix "$o"
ruby "$d/break_use.rb" "$o"
ruby "$d/break_write.rb" "$o"
sha256sum "$o"/{sample.rbs,summaries.json,uses.rbs,writes.json}
sed '/^def main /,/^namespace BreakWrite/{ /^namespace BreakWrite/!d; }' "$d/BreakWrite.lean" >"$o/BreakWrite.lean"
lean -o "$o/BreakWrite.olean" "$o/BreakWrite.lean"
lean "$d/BreakJoin.lean"
