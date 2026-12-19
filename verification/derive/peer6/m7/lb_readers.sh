#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
export LEAN_PATH="$PWD/$o"
ruby "$d/bypass_sites.rb" "$o" verification/targets/{lobsters,writebook}
ruby "$d/lb_readers.rb" verification/targets/lobsters "$o/lobsters.json" tmp/r74/fix/actual.json "$o"
cp "$d/ReaderBypass.lean" "$o"
sed 's/^def main /def phaseMain /' "$d/ReaderPhase.lean" >"$o/ReaderPhase.lean"
(cd "$o"; lean -o ReaderPhase.olean ReaderPhase.lean; lean -o ReaderBypass.olean ReaderBypass.lean)
for mode in normal allocate shadow; do
  lean --run "$d/LbReaders.lean" "$o/fields.json" "$o/slots.json" "$o/$mode.rbs" "$mode"
done
ruby "$d/lb_reader_read.rb" "$o" tmp/r74/fix/candidate.rbs
ruby "$d/bypass_inputs.rb" "$o/synthetic.json"
lean --run "$d/BypassInputs.lean" "$o/synthetic.json"
ruby "$d/lb_setters.rb" verification/targets/lobsters "$o"
for mode in open closed; do
  lean --run "$d/LbReaders.lean" "$o/closed.json" "$o/slots.json" "$o/$mode.rbs" normal "$mode"
done
ruby "$d/lb_setter_read.rb" "$o"
