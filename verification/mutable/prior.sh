#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p tmp
export LEAN_PATH
LEAN_PATH=$(mktemp -d "$PWD/tmp/prior.XXXXXX")
echo "$LEAN_PATH"
m=verification/mutable
for file in flow/Minimality flow/Flow flow/Rename flow/Name permit/Permit permit/State flow/Inventory flow/Reach flow/Sequence flow/Observer flow/Yield flow/Setup mutable/ArrayGap mutable/EachSuffix mutable/Mutation mutable/Iteration mutable/Recovery mutable/Trace mutable/Callback mutable/Interval mutable/Prior mutable/Reentry mutable/Poll mutable/Late mutable/Repair mutable/Collector mutable/Width mutable/Lift mutable/Pump mutable/Contents mutable/Exposure mutable/Outer mutable/Once mutable/Missing mutable/Delivery mutable/DeliveryInventory mutable/Repeat mutable/Epoch mutable/Lifetime mutable/Transfer mutable/Revisit mutable/Inner mutable/Twice; do
  lean -o "$LEAN_PATH/${file##*/}.olean" "verification/$file.lean"
done
bundle exec ruby "$m/prior_replay.rb" "$1" > "$LEAN_PATH/PriorCases.lean"
lean "$LEAN_PATH/PriorCases.lean"
bundle exec ruby "$m/argument.rb" "$1" > "$LEAN_PATH/Argument.lean"
lean "$LEAN_PATH/Argument.lean"
ruby "$m/poll.rb" > "$LEAN_PATH/graphs"
lean --run "$m/PollCheck.lean" "$LEAN_PATH/graphs" > "$LEAN_PATH/widths" 2> "$LEAN_PATH/apart.log"
ruby "$m/pump.rb" "$LEAN_PATH/widths"
ruby "$m/live.rb" "$LEAN_PATH/widths" "$LEAN_PATH/apart.log"
bundle exec ruby "$m/widths.rb" "$1" "$LEAN_PATH/widths" > "$LEAN_PATH/ExitCases.lean"
lean "$LEAN_PATH/ExitCases.lean"
shift
for peer in "$@"; do
  bundle exec ruby "$m/repair.rb" "$peer" > "$LEAN_PATH/RepairCases.lean"
  lean "$LEAN_PATH/RepairCases.lean"
done
(cd test/fixture/shop && bundle exec ruby ../../../verification/mutable/collector.rb) > "$LEAN_PATH/CollectorCases.lean"
lean "$LEAN_PATH/CollectorCases.lean"
if [[ -n ${OUTER_BEFORE:-} || -n ${OUTER_AFTER:-} ]]; then
  bundle exec ruby "$m/outer.rb" "${OUTER_BEFORE:?}" "${OUTER_AFTER:?}" > "$LEAN_PATH/OuterCases.lean"
  lean "$LEAN_PATH/OuterCases.lean"
fi
if [[ -n ${DELIVERY_DIR:-} || -n ${RESULT_GRAPH:-} ]]; then
  d=$(realpath "${DELIVERY_DIR:?}")
  g=$(realpath "${RESULT_GRAPH:?}")
  (cd test/fixture/shop && bundle exec ruby ../../../verification/mutable/delivery.rb "$d" "$g") > "$LEAN_PATH/DeliveryCases.lean"
  lean "$LEAN_PATH/DeliveryCases.lean"
fi
if [[ -n ${CLOSED_UNIT:-} ]]; then
  u=$(realpath "$CLOSED_UNIT")
  (cd test/fixture/shop && bundle exec ruby ../../../verification/mutable/transfer.rb "$u") > "$LEAN_PATH/TransferCases.lean"
  lean "$LEAN_PATH/TransferCases.lean"
fi
if [[ -n ${ONCE_PEER:-} ]]; then
  bundle exec ruby "$m/revisit.rb" "$ONCE_PEER" > "$LEAN_PATH/RevisitCases.lean"
else
  ruby "$m/revisit.rb" > "$LEAN_PATH/RevisitCases.lean"
fi
lean "$LEAN_PATH/RevisitCases.lean"
if [[ -n ${ONCE_PEER:-} ]]; then
  bundle exec ruby -Ilib "$m/inner.rb" "$ONCE_PEER" > "$LEAN_PATH/InnerCases.lean"
  lean "$LEAN_PATH/InnerCases.lean"
fi
ruby "$m/context.rb"
