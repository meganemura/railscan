#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p tmp
export LEAN_PATH
LEAN_PATH=$(mktemp -d "$PWD/tmp/flow.XXXXXX")
echo "$LEAN_PATH"
for file in permit/Permit permit/State flow/Minimality flow/Flow flow/Rename flow/Name flow/Cycle flow/Examples flow/Inventory flow/Gaps flow/Reach flow/Sequence flow/Order flow/Observer flow/GuardedProjection flow/Boundary flow/Expanded flow/Seal flow/Yield flow/Setup; do
  lean -o "$LEAN_PATH/${file##*/}.olean" "verification/$file.lean"
done
bundle exec ruby verification/flow/fixtures.rb "$LEAN_PATH" > "$LEAN_PATH/Tests.lean"
lean "$LEAN_PATH/Tests.lean"
for scope in parent independent; do
  bundle exec ruby verification/flow/wire.rb "$LEAN_PATH/$scope.json" "$LEAN_PATH/parent-only.json" \
    "$LEAN_PATH/candidate.rbs" > "$LEAN_PATH/$scope.lean"
done
lean "$LEAN_PATH/parent.lean" > "$LEAN_PATH/positive.log"
if lean "$LEAN_PATH/independent.lean" > "$LEAN_PATH/cut.log" 2>&1; then
  echo "lost writer accepted" >&2
  exit 1
fi
grep -q 'is false' "$LEAN_PATH/cut.log"
echo "Checked recursive calls, dispatch and conditional permit. Double deletion rejected."
ruby verification/flow/probe.rb
if [[ $# -gt 0 ]]; then
  bundle exec ruby verification/flow/peer.rb "$1" > "$LEAN_PATH/Peer.lean"
  lean "$LEAN_PATH/Peer.lean"
fi
bundle exec ruby verification/flow/shop.rb > "$LEAN_PATH/Shop.lean"
lean "$LEAN_PATH/Shop.lean" > "$LEAN_PATH/shop.log"
echo "Shop controls checked. All measured entries remain unresolved."
if [[ $# -gt 1 ]]; then
  bundle exec ruby verification/flow/observer_cases.rb "$2" > "$LEAN_PATH/ObserverCases.lean"
  lean "$LEAN_PATH/ObserverCases.lean"
fi
if [[ -n "${TYDY:-}" ]]; then
  bundle exec ruby verification/flow/expanded_probe.rb --seal
fi
bundle exec ruby verification/flow/yield_cases.rb > "$LEAN_PATH/YieldCases.lean"
lean "$LEAN_PATH/YieldCases.lean"
