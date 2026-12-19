#!/bin/bash
# Run in the research checkout using saved, hash-checked stage inputs.
# This does not publish, integrate, or run an official benchmark.
set -eu
dest=${1:?provide a fresh output directory}
mkdir "$dest"
v=verification/inference
for test in aggregate_math numeric_constants rest_entry rest_exit row_pair paired_outcomes; do
  ruby "$v/${test}_test.rb"
done
unset PAIR_ARM HOLD_PAIR HOLD_FIELD
ROOT="$dest/base"
prefix=wbc157c/sig/sigfactory
mkdir "$ROOT"
tar -xf tmp/wbc157c-backup.tar -C "$ROOT" --strip-components=3 "$prefix"
ruby "$v/numeric_constants.rb" tmp/wb1522 "$ROOT" tmp/math157.json tmp/wbbase70/full/facts.json "$dest/constants"
cp -r "$dest/constants/." "$ROOT"
PROJECT_ARRAY=1 ruby "$v/rest_entry.rb" tmp/wb1522 "$ROOT" "$dest/constants.json" app/controllers/books/leaves/moves_controller.rb app/controllers/leafables_controller.rb app/models/concerns/positionable.rb app/models/book.rb leaves "$dest/entry"
cp -r "$dest/entry/." "$ROOT"
replay_pair() {
  ruby "$v/row_pair.rb" tmp/wb1522 "$ROOT" "$dest/entry.json" app/models/concerns/positionable.rb positionable.rbs leaf.rbs "$dest/$1"
}
replay_pair union
HOLD_PAIR=1 replay_pair held
PAIR_ARM=Integer replay_pair int
PAIR_ARM=Float replay_pair float
ruby "$v/paired_outcomes.rb" "$dest/outcomes.json" tmp/align161.json "$dest/held.json" tmp/align162.json "$dest/int.json" tmp/du162.json tmp/dsu162.json tmp/align163.json "$dest/float.json" tmp/du163.json tmp/dsu163.json
cp -r "$dest/held/." "$ROOT"
ruby "$v/rest_exit.rb" tmp/wb1522 "$ROOT" "$dest/held.json" tmp/wbbase70/full/facts.json "$dest/exits"
