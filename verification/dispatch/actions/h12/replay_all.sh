#!/usr/bin/env bash
set -eu
d=verification/dispatch/actions/h12
root=$1
base=$2
archive=$3
out=$4
unset VIEW_ONLY SHADOW HOLD MIXED RECORD OVERRIDE
# All signature edits replace the target by rename. Source files stay immutable.
bash "$d/combine.sh" "$root" "$base" "$out"
out=$(realpath "$out")
probe() { GEM_PATH="$RAILS_GEMS" ruby "$d/$1.rb" >"$out/$1.json"; }
run_step() { local step=$1; shift; bundle exec ruby "$d/$step.rb" "$@"; }
check_trial() {
  (cd "$out" && "$SCARP" check --format=json --results --calls --with-fixes --output="$out/$1.json") || test $? = 1
  ruby "$d/audit.rb" "$base" "$out/$1.json" "$out/$1-audit.json"
}
probe current_probe
run_step current "$root" "$out/current_probe.json" "$out/final.json" "$out"
check_trial clock
run_step param_sites "$root" "$out/clock.json" "$out/reads.json"
run_step param_find "$root" "$out/reads.json" "$out"
probe writer_probe
bash "$d/writer_pair.sh" "$root" "$out/reads.json" "$out/writer_probe.json" "$out"
run_step assignment_exit "$root" "$out"
run_step markdown "$root" "$archive" "$out"
run_step route_exit "$root" "$archive" "$out"
run_step send_inventory "$root" "$out/sites.json"
run_step comment_exit "$root" "$out/sites.json" "$archive" "$out"
check_trial combined
run_step reader_exit "$root" "$out"
check_trial readers
ruby "$d/return_diff.rb" "$root" "$out" "$archive"
run_step threads "$root" "$out"
run_step similar "$root" "$out"
check_trial similar
run_step story_exit "$root" "$out"
run_step story_predicates "$root" "$out"
check_trial predicate
ruby "$d/return_diff.rb" "$root" "$out" "$archive"
