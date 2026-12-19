set -eu
d=$PWD/verification/dispatch/actions/h7
export SCARP_RBS_DIR=$(bundle show rbs)
for held in none Story; do
  out=tmp/${1:?new prefix}-$held
  mkdir "$out"
  cp -al tmp/strings146/{app,sig,Steepfile} "$out/"
  HOLD="::$held" bundle exec ruby "$d/self_projection.rb" ../dispatch-h7/tmp/args.json "$out"
  (cd "$out"; ../../../dispatch-scarp/tmp/baseline check --with-fixes --format=json --calls --results --output="$PWD/after.json") || test $? = 1
  ruby "$d/../lb_check_tail.rb" tmp/strings146/after.json "$out/after.json"
done
