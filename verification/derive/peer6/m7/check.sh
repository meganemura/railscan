set -eu
here=$(realpath "$(dirname "$0")")
peer=$(realpath "$1")
mkdir "$5"
out=$(realpath "$5")
ruby "$here/join.rb" "$2" "$3" "$4" > "$out/input.json"
cd "$out"
cp "$peer"/{SourceExits,Body}.lean .
cp "$here/../m6/ParamCore.lean" .
# Use the decoder of 89f58dae; preserve the older checker for e9222080.
sed 's/arg.toInt?/Body.decimal arg/g;/^def main/,$d' "$here/../m6/Simple.lean" > Simple.lean
sha256sum -c <<'HASH'
0b29c8f66b6c85cf93eb55a66bd971abff1d1615104432c4fae2647efd427546  Body.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
94c09af319cc409ffac7c6a1bacf272f3a37d25e470d11b2478e58d92aec53e8  ParamCore.lean
c6ee09e44cc7c853320f0ff8cbf343934b49c9d706033468edd43f000f8a5cb2  Simple.lean
HASH
export LEAN_PATH=.
for n in SourceExits Body ParamCore Simple; do
  lean -DmaxHeartbeats=1600000 -o "$n.olean" "$n.lean"
done
lean --run "$here/Stage.lean" input.json
