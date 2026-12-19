#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
r=tmp/r91
o=$1
mkdir "$o"
ruby "$d/column_projection.rb" "$r"/{wbfacts.json,ssource1,records2} "$o/cols"
bash "$d/column_validate.sh" "$r/envelope1" "$o/cols"
ruby "$d/column_read.rb" "$r/envelope1/libs" "$o/cols"
lean --run "$d/Columns.lean" "$o/cols/checked.json"
ruby "$d/counter_projection.rb" "$r"/{wbfacts.json,ssource1,records2/domain.json} "$o"/{cols,counts} "$r/optimistic.rb"
ruby "$d/counter_read.rb" "$r/envelope1/libs" "$o/counts"
bash "$d/column_validate.sh" "$r/envelope1" "$o/counts"
lean --run "$d/Counters.lean" "$o/counts/checked.json"
ruby "$d/column_read.rb" "$r/envelope1/libs" "$o/counts" "$o/cols/columns.json" "$o/counts/rechecked.json"
cmp "$o/cols/checked.json" "$o/counts/rechecked.json"
sed '/^def main/,$d' "$d/Columns.lean" > "$o/Columns.lean"
(cd "$o"; lean -o Columns.olean Columns.lean)
for dir in cols counts; do
  ruby "$d/column_callers.rb" verification/targets/writebook "$r/wbfacts.json" "$o/$dir" "$o/cols/checked.json" "$o/$dir/callers.json"
  LEAN_PATH="$o" lean --run "$d/ColumnCallers.lean" "$o/cols/checked.json" "$o/$dir/callers.json"
done
cmp "$o"/{cols,counts}/callers.json
sha256sum "$o"/{cols,counts}/{checked,callers}.json
