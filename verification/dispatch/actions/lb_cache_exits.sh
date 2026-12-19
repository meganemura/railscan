set -eu
d=$PWD/verification/dispatch/actions
out=tmp/${1:?output from lb_cache_options.sh}
export SCARP_RBS_DIR=$(bundle show rbs)
for mode in cache_fetch none upvoted_association block_entries Story_cache_domain; do
  HOLD=$mode bundle exec ruby "$d/lb_cache_exits.rb" tmp/allbool "$out"
  mv "$out/exits.json" "$out/exit-$mode.proof.json"
  (cd "$out" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$PWD/exit-$mode.json") || test $? = 1
  ruby "$d/lb_check_tail.rb" "$out/broad.json" "$out/exit-$mode.json"
done
