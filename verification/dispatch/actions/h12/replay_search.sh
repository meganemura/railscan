#!/usr/bin/env bash
set -eu
d=verification/dispatch/actions/h12
out=$(realpath "$1")
tag=$2
base="$out/sig/sigfactory/search.rbs"
test ! -e "$out/$tag-base.rbs"
cp "$base" "$out/$tag-base.rbs"
run() {
  local name=$1
  local report="$out/$tag-$name.json"
  test ! -e "$report"
  bundle exec ruby "$d/reader_states.rb" "$out/$tag-base.rbs" "$out"
  bundle exec ruby "$d/search_exits.rb" "$out"
  bundle exec ruby "$d/search_branch.rb" "$out"
  bundle exec ruby "$d/merge_sites.rb" "$out" "$2" iteration
  cp "$out/search-branch.json" "$out/$tag-$name-proof.json"
  (cd "$out" && DISPATCH_READS="$out/merged.tsv" "$SCARP" check --format=json --results --calls --with-fixes --output="$report") || test $? = 1
  ruby "$d/search_audit.rb" "$out/$2.json" "$report"
}
unset COLD_PAGE HOLD
HOLD=no_array_mutation run withdrawn "$3"
run active "$3"
ruby "$d/audit.rb" "$out/$tag-withdrawn.json" "$out/$tag-active.json" "$out/$tag-audit.json"
