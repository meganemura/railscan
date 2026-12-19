set -eu
dest=tmp/${1:?fresh folder}
mkdir "$dest"
cp -al tmp/allbool/{app,sig,Steepfile} "$dest/"
export SCARP_RBS_DIR=$(bundle show rbs)
d=$PWD/verification/dispatch/actions/h7
for mode in full '::Search#invalid' writes full2;do
 HOLD="$mode" bundle exec ruby "$d/string_projection.rb" ../dispatch-h7/tmp/args.json "$dest"
 bundle exec ruby "$d/search_projection.rb" "$dest"
 cp "$dest/sig/sigfactory/search.rbs" "$dest/$mode.txt"
done
cmp "$dest/full.txt" "$dest/full2.txt"
cmp "$dest/::Search#invalid.txt" tmp/allbool/sig/sigfactory/search.rbs
(cd "$dest"; ../../../dispatch-scarp/tmp/baseline check --with-fixes --format=json --calls --results --output="$PWD/after.json") || test $? = 1
ruby "$d/../lb_check_tail.rb" ../dispatch-scarp/tmp/allbool-baseline-on.json "$dest/after.json"
