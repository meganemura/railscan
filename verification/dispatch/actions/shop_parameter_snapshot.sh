set -eu
root=$PWD
d=$root/verification/dispatch/actions
export SCARP_RBS_DIR=$(bundle show rbs)
out=$root/tmp/${1:?new directory}
mkdir "$out"
for id in IqgMhO K0ZzYL;do
  src=tmp/derive.$id
  mkdir "$out/$id"
  cp -al "$src"/{app,test,sig} "$out/$id/"
  sed '/^target /a\  library "monitor", "delegate", "minitest", "erb", "uri"' "$src/Steepfile" > "$out/$id/Steepfile"
  bundle exec ruby "$d/wb_private_inputs.rb" "$src/.sigfactory/facts.json" "$out/$id/targets.json"
  (cd "$out/$id" && "$root/tmp/sc1755/target/debug/scarp" check --format=json --calls --results --output=report.json) || test $? = 1
done
