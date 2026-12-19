set -euo pipefail
here=$(realpath "$(dirname "$0")")
peer=$(realpath "$1")
root=$(realpath "$2")
sig=$(realpath "$3")
old=$(realpath "$4")
mkdir "$5"
out=$(realpath "$5")
cd "$peer"
sha256sum -c <<'HASH'
66210d2fa1e23b2262fc8adf92bfe97de4c2d9d5c27cc291101c3b0f69800753  inventory.rb
784cbf403a6442f766d5f2c13cf515f026bc98bba79411e041c0e1e0156768b4  lower.rb
0b29c8f66b6c85cf93eb55a66bd971abff1d1615104432c4fae2647efd427546  Body.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
2c0ffd848939ca01523c088daef8c982c3d30397fd31212685d6c1c2736f41b4  RecordHeap.lean
cb73801627e803badcca737698a6d643f3384d6230c98e36c6cc4fbf608ec301  ParamConnection.lean
821cdead4bec07fc9af03a237b650f1f7092cae4c9c0882575a8b766ac124e6c  Param.lean
HASH
ruby lower.rb "$root" "$out/current" > "$out/stats"
ruby "$here/simple.rb" "$root" "$out/current/rows.json" "$sig" "$out/simple.json"
cmp "$old" "$out/simple.json"
ruby -rjson -e 'a=JSON.parse(File.read(ARGV[0])).select { JSON.parse(_1["id"])[0].last=="to_param" }; File.write(ARGV[1],JSON.generate(a))' "$out/simple.json" "$out/param.json"
export LEAN_PATH=$(mktemp -d)
for f in SourceExits Body RecordHeap; do lean -o "$LEAN_PATH/$f.olean" "$f.lean"; done
lean -DmaxHeartbeats=1200000 -o "$LEAN_PATH/Param.olean" --run Param.lean "$out/param.json"
lean -o "$LEAN_PATH/ParamConnection.olean" ParamConnection.lean
lean "$here/BoundRead.lean"
