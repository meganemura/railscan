#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p tmp
export LEAN_PATH
LEAN_PATH=$(mktemp -d "$PWD/tmp/mutable.XXXXXX")
echo "$LEAN_PATH"
m=verification/mutable
for file in flow/Minimality flow/Flow flow/Rename flow/Name permit/Permit permit/State flow/Inventory flow/Reach flow/Sequence flow/Observer flow/Yield flow/Setup mutable/ArrayGap mutable/EachSuffix mutable/Mutation mutable/Iteration mutable/Recovery mutable/Trace mutable/Callback; do
  lean -o "$LEAN_PATH/${file##*/}.olean" "verification/$file.lean"
done
if [[ $# -gt 0 ]]; then
  bundle exec ruby -Ilib "$m/produce.rb" "$1" > "$LEAN_PATH/current.json"
  cmp "$m/decisions.json" "$LEAN_PATH/current.json"
fi
bundle exec ruby "$m/replay.rb" "$m/decisions.json" > "$LEAN_PATH/Cases.lean"
lean "$LEAN_PATH/Cases.lean"
ruby "$m/iteration.rb"
ruby "$m/array_gap_replay.rb" > "$LEAN_PATH/Gap.lean"
lean "$LEAN_PATH/Gap.lean"
ruby "$m/recovery.rb" > "$LEAN_PATH/RecoveryCases.lean"
lean "$LEAN_PATH/RecoveryCases.lean"
ruby "$m/trace.rb" > "$LEAN_PATH/TraceCases.lean"
lean "$LEAN_PATH/TraceCases.lean"
ruby "$m/callback.rb"
