set -eu
d=$PWD/verification/dispatch/actions
root=tmp/allbool
out=tmp/${1:?fresh directory}
mkdir "$out"
cp -al "$root"/{sig,app,Steepfile} "$out/"
export SCARP_RBS_DIR=$(bundle show rbs)
unset HOLD NARROW
for mode in narrow broad user_domain interval_constants entries core string_params reset; do
  case "$mode" in
    narrow) NARROW=1 bundle exec ruby "$d/lb_cache_options.rb" "$root" "$out";;
    broad|reset) bundle exec ruby "$d/lb_cache_options.rb" "$root" "$out";;
    *) HOLD=$mode bundle exec ruby "$d/lb_cache_options.rb" "$root" "$out";;
  esac
  mv "$out/proof.json" "$out/$mode.proof.json"
  case "$mode" in
    narrow|broad|user_domain|interval_constants|entries)
    (cd "$out" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$PWD/$mode.json") || test $? = 1
    ruby "$d/lb_check_tail.rb" "$root/base.json" "$out/$mode.json";;
    reset) cmp "$out/broad.proof.json" "$out/reset.proof.json";;
  esac
done
