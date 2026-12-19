set -euo pipefail
here=$(realpath "$(dirname "$0")")
peer=$(realpath "$1")
root=$(realpath "$2")
sig=$(realpath "$3")
if [ -n "${5:-}" ]; then full=$(realpath "$5"); fi
mkdir "$4"
out=$(realpath "$4")
cd "$peer"
sha256sum -c <<'HASH'
8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc  inventory.rb
ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1  lower.rb
e92267ac69fbd66cc862102f85cabc516024d9220bed91a5a2c7ed6615695542  Body.lean
d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac  SourceExits.lean
HASH
ruby lower.rb "$root" "$out/current" > "$out/stats"
ruby "$here/param.rb" "$root" "$out/current/rows.json" "$sig" "$out/params.json"
export LEAN_PATH=$(mktemp -d)
lean -o "$LEAN_PATH/SourceExits.olean" SourceExits.lean
lean -o "$LEAN_PATH/Body.olean" Body.lean
lean -R "$here" -o "$LEAN_PATH/ParamCore.olean" "$here/ParamCore.lean"
lean --run "$here/Param.lean" "$out/params.json"
if [ -n "${5:-}" ]; then
  ruby "$here/simple.rb" "$root" "$out/current/rows.json" "$full" "$out/simple.json"
  lean -R "$here" -o "$LEAN_PATH/Simple.olean" --run "$here/Simple.lean" "$out/simple.json"
  lean "$here/FieldState.lean"
fi
