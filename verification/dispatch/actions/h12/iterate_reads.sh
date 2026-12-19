#!/usr/bin/env bash
# Start each dependency revision from the unmodified checker result.
set -eu
d=verification/dispatch/actions/h12
root=$1
out=$(realpath "$2")
tag=$3
run_step() { local step=$1; shift; bundle exec ruby "$d/$step.rb" "$@"; }
run_step story_exit "$root" "$out"
COMMENTS=1 run_step read_sites "$out"
run_step helper_reads "$out"
base="$out/$tag-control.json"
test ! -e "$base"
(cd "$out" && env -u DISPATCH_READS "$SCARP" check --format=json --results --calls --with-fixes --output="$base") || test $? = 1
ruby "$d/audit.rb" "$out/predicate.json" "$base" "$out/$tag-control-audit.json"
prev="$base"
for i in 1 2 3 4;do
  run_step local_reads "$out" "$prev"
  run_step region_reads "$out" "$prev"
  run_step merge_sites "$out" reads local region helper
  if test "$i" -gt 1 && cmp -s "$out/merged.tsv" "$out/$tag-$((i-1)).tsv";then
    echo "stable in round $i"
    exit 0
  fi
  cp "$out/merged.tsv" "$out/$tag-$i.tsv"
  for kind in helper-proof local region story-proof;do cp "$out/$kind.json" "$out/$tag-$i-$kind.json";done
  prev="$out/$tag-$i.json"
  test ! -e "$prev"
  (cd "$out" && DISPATCH_READS="$out/$tag-$i.tsv" "$SCARP" check --format=json --results --calls --with-fixes --output="$prev") || test $? = 1
  ruby "$d/audit.rb" "$base" "$prev" "$out/$tag-$i-audit.json"
done
echo 'unstable, hold all generated reads' >&2
exit 2
