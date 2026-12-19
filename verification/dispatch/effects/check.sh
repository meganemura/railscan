#!/bin/bash
# Run from the independent research checkout root.
set -eu
d=verification/dispatch/effects
cp "$d/Idle.lean" tmp/effects3/
(
  cd tmp/effects3
  export LEAN_PATH=.
  for i in Permit State Inventory Reach Minimality Flow Rename Name Sequence Observer Yield Setup Idle; do
    lean -o "$i.olean" "$i.lean"
  done
)
ruby "$d/entries.rb"
ruby "$d/joint.rb" >tmp/events
ruby "$d/reentry.rb" >tmp/reentry
ruby "$d/arguments.rb" >tmp/args
# Each subexperiment requires replay.rb. Repeated fixtures are identical.
ruby -rjson -e 'puts ARGF.each_line.to_a.uniq' tmp/events tmp/reentry tmp/args >tmp/unique.jsonl
ruby "$d/export.rb" tmp/unique.jsonl >tmp/effects3/Checks.lean
(cd tmp/effects3 && export LEAN_PATH=. && lean Checks.lean && lean Aliases.lean)
