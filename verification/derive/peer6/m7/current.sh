set -euo pipefail
# Usage: bash current.sh ce81b6a8-dir LB s4.tsv lines.json simple.json old-rows.json new-out
here=$(realpath "$(dirname "$0")")
peer=$(realpath "$1")
root=$(realpath "$2")
table=$(realpath "$3")
lines=$(realpath "$4")
simple=$(realpath "$5")
old=$(realpath "$6")
mkdir "$7"
export LEAN_PATH=$(realpath "$7")
cd "$LEAN_PATH"
cp "$peer"/{SourceExits.lean,Body.lean,Terminal.lean,inventory.rb,lower.rb} .
sha256sum -c <<'HASH'
82eff8bc86d59d993ff55224a0dda1dd75d6edce87539e90775553e4b0e43636  lower.rb
40fac298dd56f8ea8a01f3a487cbb473bff7779a6a0d6ebaf23d9a6e8536de11  inventory.rb
c873127b24f5af98deee5ed39eab6c1d8f2994a9ab21de90d1b88914a4d83869  Body.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
f6c91c2f4341d97fbcf58328b2e3b01f521841544050b221908c459b160febc5  Terminal.lean
HASH
ruby lower.rb "$root" cur > stats
ruby "$here/compare.rb" "$old" cur/rows.json "$table" "$simple" >same
ruby "$here/terminal.rb" cur/rows.json "$table" "$lines" "$root" >term.json
ruby "$here/join.rb" "$table" "$lines" "$simple" >input.json
cp "$here/../m6/ParamCore.lean" .
sed 's/arg.toInt?/Body.decimal arg/g;/^def main/,$d' "$here/../m6/Simple.lean" > Simple.lean
for n in SourceExits Body Terminal ParamCore Simple; do
  lean -DmaxHeartbeats=1800000 -o "$n.olean" "$n.lean"
done
lean --run "$here/Stage.lean" input.json
bash "$here/replay.sh" . "$root" "$old" "$table" "$lines"
lean -R "$here" -DmaxHeartbeats=1800000 -o NoReturn.olean "$here/NoReturn.lean"
lean -R "$here" -o Send.olean --run "$here/Send.lean" term.json | tee send.log
grep -F "'Send.checked' depends on axioms:" send.log
ruby -rjson -e 'a=File.readlines("same").map(&:to_i);b=JSON.parse(File.readlines("send.log")[-2]);raise unless a.size==22 && b.size==76 && (a|b).size==92; p [a&b,(a|b).size]'
M7_INPUT=term.json lean "$here/Parameters.lean"
