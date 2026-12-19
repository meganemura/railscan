# Run from the research worktree with the matching product tree next door.
set -eu
d=$PWD/verification/dispatch/actions
r=$PWD/tmp
p=$r/check1764
t=$r/private2200.json
out=$r/${1:?new folder}
mkdir "$out"
report=$r/${COLD:-cold2205}/scarp.json
erased=$r/${ERASE:-erase2204}
for round in 1 2 3 4 5 6; do
  echo "round $round"
  if [ "${PACK:-0}" = 1 ];then
    (cd ../dispatch-product && bundle exec ruby "$d/wb_keyword_pack.rb" "$t" "$p" "$report" "$out/$round.pack")
    report="$out/$round.pack"
  fi
  if [ "${IVAR:-0}" = 1 ];then
    ruby "$d/wb_private_ivar.rb" "$r/wb194/full/facts.json" "$p" "$report" "$out/$round.ivar"
    report="$out/$round.ivar"
  fi
  (cd ../dispatch-product && bundle exec ruby "$d/wb_private_delta.rb" "$t" "$p" "$report" "$out/$round.json") >"$out/$round.log"
  head -1 "$out/$round.log"
  if [ "$round" -gt 1 ] && cmp -s "$out/$round.json" "$out/$((round-1)).json";then
    echo stable
    exit
  fi
  RESTORE=1 bundle exec ruby "$d/wb_erase_private.rb" "$erased" "$out/$round.json" "$out/$round.tree"
  cp -rn "$erased/." "$out/$round.tree/"
  bash "$d/wb_recheck_private.sh" "$out/$round.tree" "tmp/$1/$round.check"
  report=$out/$round.check/scarp.json
done
exit 2
